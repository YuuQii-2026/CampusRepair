const express = require('express');
const { transaction } = require('../db');
const { HttpError } = require('../middleware/error');
const { addLog, notify, parseId } = require('../services/common');
const { STATUSES, listOrders, getDetail } = require('../services/orders');
const { listWorkersWithLoad, workersForCategory, pickWorker, assignOrder, openOrder } = require('../services/dispatcher');
const stats = require('../services/stats');

const router = express.Router();

router.get('/orders', (req, res) => {
  const conds = [];
  const params = [];
  const { status, overdue, priority } = req.query;
  if (status) {
    if (!STATUSES.includes(status)) throw new HttpError(400, '状态不合法');
    conds.push('o.status = ?');
    params.push(status);
  }
  if (overdue === '1') conds.push('o.overdue = 1');
  if (priority) {
    if (!['normal', 'urgent'].includes(priority)) throw new HttpError(400, '优先级不合法');
    conds.push('o.priority = ?');
    params.push(priority);
  }
  res.json({ orders: listOrders(req.app.locals.db, conds, params) });
});

router.get('/workers', (req, res) => {
  res.json({ workers: listWorkersWithLoad(req.app.locals.db) });
});

// 传 workerId 为手动指派；不传则按专长和负载智能派单
router.post('/orders/:id/assign', (req, res) => {
  const db = req.app.locals.db;
  const id = parseId(req.params.id);
  const order = db.prepare('SELECT id, category FROM orders WHERE id = ?').get(id);
  if (!order) throw new HttpError(404, '工单不存在');
  let workerId;
  let mode = 'manual';
  if (req.body && req.body.workerId) {
    workerId = parseId(req.body.workerId);
  } else {
    const picked = pickWorker(db, order.category);
    if (!picked) throw new HttpError(409, '当前没有可用的维修人员');
    workerId = picked.id;
    mode = 'auto';
  }
  const worker = assignOrder(db, id, workerId, req.user.id, mode);
  res.json({ order: getDetail(db, id), assignedTo: { id: worker.id, name: worker.name }, mode });
});

router.post('/orders/:id/open', (req, res) => {
  const db = req.app.locals.db;
  const id = parseId(req.params.id);
  openOrder(db, id, req.user.id);
  res.json({ order: getDetail(db, id) });
});

router.post('/orders/:id/urge', (req, res) => {
  const db = req.app.locals.db;
  const id = parseId(req.params.id);
  const note = String((req.body && req.body.note) || '').trim().slice(0, 200) || null;
  transaction(db, () => {
    const order = db.prepare('SELECT * FROM orders WHERE id = ?').get(id);
    if (!order) throw new HttpError(404, '工单不存在');
    if (!['open', 'assigned', 'processing'].includes(order.status)) {
      throw new HttpError(409, order.status === 'pending' ? '待派单的旧工单请先派单或放入工单广场' : '该状态的工单无需督办');
    }
    db.prepare('UPDATE orders SET urge_count = urge_count + 1 WHERE id = ?').run(id);
    addLog(db, id, req.user.id, '管理员督办', note);
    const text = `${order.order_no} 请尽快处理${order.overdue ? '（已超时）' : ''}${note ? '：' + note : ''}`;
    if (order.worker_id) {
      notify(db, order.worker_id, id, 'urge', '管理员督办提醒', text);
    } else {
      for (const w of workersForCategory(db, order.category)) notify(db, w.id, id, 'urge', '管理员督办提醒', text);
    }
  });
  res.json({ order: getDetail(db, id) });
});

router.get('/stats/overview', (req, res) => {
  res.json(stats.overview(req.app.locals.db));
});

router.get('/stats/damage', (req, res) => {
  const by = String(req.query.by || 'category');
  res.json({ by, items: stats.damageFrequency(req.app.locals.db, by) });
});

router.get('/stats/workers', (req, res) => {
  res.json({ workers: stats.workerPerformance(req.app.locals.db) });
});

module.exports = router;
