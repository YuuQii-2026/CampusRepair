const express = require('express');
const { transaction } = require('../db');
const { HttpError } = require('../middleware/error');
const { upload } = require('../middleware/upload');
const { addLog, notify, parseId } = require('../services/common');
const { STATUSES, listOrders, getDetail, deleteFiles, optionalCoord } = require('../services/orders');

const router = express.Router();

// 取分给当前维修人员的工单，并检查状态；hint 是状态不对时给用户看的提示
function ownOrder(db, id, workerId, statuses, hint) {
  const order = db.prepare('SELECT * FROM orders WHERE id = ? AND worker_id = ?').get(id, workerId);
  if (!order) throw new HttpError(404, '工单不存在或不属于你');
  if (!statuses.includes(order.status)) throw new HttpError(409, hint || '当前工单状态不允许此操作');
  return order;
}

// 抢单池：紧急工单在前，其次按截止时间先后
router.get('/pool', (req, res) => {
  const orders = listOrders(req.app.locals.db, [`o.status = 'open'`]).sort(
    (a, b) => (b.priority === 'urgent') - (a.priority === 'urgent') || a.due_at - b.due_at
  );
  res.json({ orders });
});

router.get('/orders', (req, res) => {
  const conds = ['o.worker_id = ?'];
  const params = [req.user.id];
  if (req.query.status) {
    if (!STATUSES.includes(req.query.status)) throw new HttpError(400, '状态不合法');
    conds.push('o.status = ?');
    params.push(req.query.status);
  }
  res.json({ orders: listOrders(req.app.locals.db, conds, params) });
});

// 抢单：条件更新保证并发时只有一人成功
router.post('/orders/:id/grab', (req, res) => {
  const db = req.app.locals.db;
  const id = parseId(req.params.id);
  const grabbed = transaction(db, () => {
    const result = db
      .prepare(`UPDATE orders SET status = 'assigned', worker_id = ?, assigned_at = ? WHERE id = ? AND status = 'open'`)
      .run(req.user.id, Date.now(), id);
    if (Number(result.changes) === 0) return false;
    const order = db.prepare('SELECT order_no, reporter_id FROM orders WHERE id = ?').get(id);
    addLog(db, id, req.user.id, '维修人员抢单', `维修人员：${req.user.name}`);
    notify(db, order.reporter_id, id, 'progress', '维修人员已接单', `${order.order_no} 由 ${req.user.name} 负责`);
    return true;
  });
  if (!grabbed) throw new HttpError(409, '手慢了，工单已被抢走或不在抢单池');
  res.json({ order: getDetail(db, id) });
});

router.post('/orders/:id/checkin', (req, res) => {
  const db = req.app.locals.db;
  const id = parseId(req.params.id);
  const body = req.body || {};
  const lat = optionalCoord(body.lat, -90, 90, '纬度');
  const lng = optionalCoord(body.lng, -180, 180, '经度');
  if ((lat === null) !== (lng === null)) throw new HttpError(400, '纬度和经度需同时提供');
  transaction(db, () => {
    const order = ownOrder(db, id, req.user.id, ['assigned', 'processing']);
    if (db.prepare('SELECT 1 AS x FROM attendance WHERE order_id = ? AND worker_id = ?').get(id, req.user.id)) {
      throw new HttpError(409, '该工单已签到');
    }
    const now = Date.now();
    db.prepare('INSERT INTO attendance (worker_id, order_id, lat, lng, created_at) VALUES (?,?,?,?,?)').run(req.user.id, id, lat, lng, now);
    db.prepare(`UPDATE orders SET status = 'processing', started_at = COALESCE(started_at, ?) WHERE id = ?`).run(now, id);
    addLog(db, id, req.user.id, '现场签到', lat !== null ? `定位 ${lat.toFixed(5)}, ${lng.toFixed(5)}` : '未获取到定位');
    notify(db, order.reporter_id, id, 'progress', '维修人员已到场', `${order.order_no} 正在处理中`);
  });
  res.json({ order: getDetail(db, id) });
});

router.post('/orders/:id/photos', upload.array('photos', 3), (req, res) => {
  const files = req.files || [];
  try {
    if (!files.length) throw new HttpError(400, '请选择要上传的照片');
    const db = req.app.locals.db;
    const id = parseId(req.params.id);
    transaction(db, () => {
      ownOrder(db, id, req.user.id, ['processing'], '请先现场签到后再上传维修结果照片');
      const add = db.prepare('INSERT INTO order_photos (order_id, kind, path, created_at) VALUES (?,?,?,?)');
      for (const f of files) add.run(id, 'repair', f.filename, Date.now());
      addLog(db, id, req.user.id, '上传维修结果照片', `${files.length} 张`);
    });
    res.json({ order: getDetail(db, id) });
  } catch (err) {
    deleteFiles(files.map((f) => f.path));
    throw err;
  }
});

router.post('/orders/:id/materials', (req, res) => {
  const db = req.app.locals.db;
  const id = parseId(req.params.id);
  const items = req.body && req.body.items;
  if (!Array.isArray(items) || items.length === 0 || items.length > 20) throw new HttpError(400, '请填写耗材清单');
  const parsed = items.map((it) => ({ materialId: parseId(it && it.materialId), quantity: Number(it && it.quantity) }));
  for (const it of parsed) {
    if (!Number.isInteger(it.quantity) || it.quantity < 1 || it.quantity > 999) {
      throw new HttpError(400, '数量需为 1~999 的整数');
    }
  }
  transaction(db, () => {
    ownOrder(db, id, req.user.id, ['processing'], '请先现场签到后再登记耗材');
    const find = db.prepare('SELECT id, name, unit FROM materials WHERE id = ?');
    const add = db.prepare('INSERT INTO order_materials (order_id, material_id, quantity, created_at) VALUES (?,?,?,?)');
    const names = [];
    for (const it of parsed) {
      const material = find.get(it.materialId);
      if (!material) throw new HttpError(400, '耗材不存在');
      add.run(id, material.id, it.quantity, Date.now());
      names.push(`${material.name} ×${it.quantity}${material.unit}`);
    }
    addLog(db, id, req.user.id, '登记维保耗材', names.join('、'));
  });
  res.json({ order: getDetail(db, id) });
});

router.post('/orders/:id/complete', (req, res) => {
  const db = req.app.locals.db;
  const id = parseId(req.params.id);
  const note = String((req.body && req.body.note) || '').trim().slice(0, 300) || null;
  transaction(db, () => {
    const order = ownOrder(db, id, req.user.id, ['processing'], '请先现场签到后再完工');
    const { c } = db.prepare(`SELECT COUNT(*) AS c FROM order_photos WHERE order_id = ? AND kind = 'repair'`).get(id);
    if (c === 0) throw new HttpError(409, '请先上传维修结果照片');
    const now = Date.now();
    db.prepare(`UPDATE orders SET status = 'done', done_at = ?, overdue = MAX(overdue, ?) WHERE id = ?`).run(now, now > order.due_at ? 1 : 0, id);
    addLog(db, id, req.user.id, '维修完成', note);
    notify(db, order.reporter_id, id, 'done', '维修已完成，请评价', `${order.order_no} 已处理完毕，欢迎对本次服务评分`);
  });
  res.json({ order: getDetail(db, id) });
});

module.exports = router;
