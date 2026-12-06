const express = require('express');
const fs = require('fs');
const config = require('../config');
const { transaction } = require('../db');
const { requireRole } = require('../middleware/auth');
const { HttpError } = require('../middleware/error');
const { upload } = require('../middleware/upload');
const { classifyWithImages } = require('../services/classifier');
const { addLog, notify, notifyAdmins, slaMinutes, genOrderNo, parseId } = require('../services/common');
const { STATUSES, listOrders, getDetail, canView, deleteFiles, optionalCoord } = require('../services/orders');
const { workersForCategory } = require('../services/dispatcher');

const router = express.Router();

router.get('/', requireRole('reporter'), (req, res) => {
  const conds = ['o.reporter_id = ?'];
  const params = [req.user.id];
  if (req.query.status) {
    if (!STATUSES.includes(req.query.status)) throw new HttpError(400, '状态不合法');
    conds.push('o.status = ?');
    params.push(req.query.status);
  }
  res.json({ orders: listOrders(req.app.locals.db, conds, params) });
});

router.get('/:id', (req, res) => {
  const id = parseId(req.params.id);
  const order = getDetail(req.app.locals.db, id);
  if (!order || !canView(req.user, order)) throw new HttpError(404, '工单不存在');
  res.json({ order });
});

router.post('/', requireRole('reporter'), upload.array('photos', 3), async (req, res) => {
  const files = req.files || [];
  try {
    const db = req.app.locals.db;
    const body = req.body || {};
    const description = String(body.description || '').trim();
    if (description.length < 2 || description.length > 500) throw new HttpError(400, '故障描述需为 2~500 字');
    const priority = body.priority || 'normal';
    if (!['normal', 'urgent'].includes(priority)) throw new HttpError(400, '优先级不合法');
    const locationId = body.locationId ? parseId(body.locationId) : null;
    if (locationId && !db.prepare('SELECT 1 AS x FROM locations WHERE id = ?').get(locationId)) {
      throw new HttpError(400, '报修位置不存在');
    }
    const locationText = String(body.locationText || '').trim().slice(0, 100) || null;
    if (!locationId && !locationText) throw new HttpError(400, '请选择或填写报修位置');
    const lat = optionalCoord(body.lat, -90, 90, '纬度');
    const lng = optionalCoord(body.lng, -180, 180, '经度');
    const submittedConfidence = Number(body.aiConfidence);
    const submittedCategory = String(body.aiCategory || '');
    const submittedSummary = String(body.aiSummary || '').trim().slice(0, 240);
    const ai = config.categories.includes(submittedCategory) && Number.isFinite(submittedConfidence)
      ? { category: submittedCategory, confidence: Math.max(0, Math.min(1, submittedConfidence)), source: 'vision-model', imageAnalyzed: body.aiImageAnalyzed === 'true', summary: submittedSummary }
      : await classifyWithImages({
          text: description,
          fileNames: files.map((f) => f.originalname),
          files: files.map((f) => ({ ...f, buffer: fs.readFileSync(f.path) })),
        });
    const category = body.category ? String(body.category) : ai.category;
    if (!config.categories.includes(category)) throw new HttpError(400, '故障类别不合法');

    const orderId = transaction(db, () => {
      const now = Date.now();
      const orderNo = genOrderNo(db);
      const result = db
        .prepare(
          `INSERT INTO orders (order_no, reporter_id, location_id, location_text, lat, lng, category, description, priority, status, ai_category, ai_confidence, ai_summary, created_at, due_at)
           VALUES (?,?,?,?,?,?,?,?,?,'open',?,?,?,?,?)`
        )
        .run(orderNo, req.user.id, locationId, locationText, lat, lng, category, description, priority, ai.category, ai.confidence, ai.summary || null, now, now + slaMinutes(priority) * 60000);
      const id = Number(result.lastInsertRowid);
      const addPhoto = db.prepare('INSERT INTO order_photos (order_id, kind, path, created_at) VALUES (?,?,?,?)');
      for (const f of files) addPhoto.run(id, 'report', f.filename, now);
      addLog(db, id, req.user.id, '提交报修', `${category} · ${priority === 'urgent' ? '紧急' : '普通'}`);
      addLog(db, id, null, '进入工单广场', null);
      notifyAdmins(db, id, 'new_order', '收到新的报修工单', `${orderNo} · ${category} · ${priority === 'urgent' ? '紧急' : '普通'}`);
      const level = priority === 'urgent' ? '紧急' : '普通';
      for (const worker of workersForCategory(db, category)) {
        notify(db, worker.id, id, 'pool', '工单广场有新工单', `${orderNo} · ${category} · ${level}`);
      }
      return id;
    });
    res.status(201).json({ order: getDetail(db, orderId) });
  } catch (err) {
    deleteFiles(files.map((f) => f.path));
    throw err;
  }
});

router.post('/:id/review', requireRole('reporter'), (req, res) => {
  const db = req.app.locals.db;
  const id = parseId(req.params.id);
  const rating = Number(req.body && req.body.rating);
  if (!Number.isInteger(rating) || rating < 1 || rating > 5) throw new HttpError(400, '评分需为 1~5 的整数');
  const comment = String((req.body && req.body.comment) || '').trim().slice(0, 300) || null;
  transaction(db, () => {
    const order = db.prepare('SELECT id, reporter_id, worker_id, status FROM orders WHERE id = ?').get(id);
    if (!order || order.reporter_id !== req.user.id) throw new HttpError(404, '工单不存在');
    if (order.status !== 'done') {
      throw new HttpError(409, order.status === 'reviewed' ? '该工单已评价' : '维修完成后才能评价');
    }
    db.prepare('INSERT INTO reviews (order_id, reporter_id, worker_id, rating, comment, created_at) VALUES (?,?,?,?,?,?)')
      .run(id, req.user.id, order.worker_id, rating, comment, Date.now());
    db.prepare(`UPDATE orders SET status = 'reviewed' WHERE id = ?`).run(id);
    addLog(db, id, req.user.id, '服务评价', `${rating} 星${comment ? '：' + comment : ''}`);
    if (order.worker_id) notify(db, order.worker_id, id, 'review', '收到新的服务评价', `工单获得 ${rating} 星评价`);
  });
  res.json({ order: getDetail(db, id) });
});

module.exports = router;
