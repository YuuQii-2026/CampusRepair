const { transaction } = require('../db');
const { HttpError } = require('../middleware/error');
const { addLog, notify } = require('./common');

function listWorkersWithLoad(db) {
  return db
    .prepare(
      `SELECT u.id, u.name, u.phone, u.skill,
         (SELECT COUNT(*) FROM orders o WHERE o.worker_id = u.id AND o.status IN ('assigned', 'processing')) AS active_count
       FROM users u WHERE u.role = 'worker' ORDER BY u.id`
    )
    .all();
}

function skillsOf(worker) {
  return String(worker.skill || '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean);
}

// 有专长匹配的维修人员就只返回他们，否则退回到全部维修人员
function workersForCategory(db, category) {
  const all = listWorkersWithLoad(db);
  const skilled = all.filter((w) => skillsOf(w).includes(category));
  return skilled.length ? skilled : all;
}

// 智能派单：专长优先，其次当前未完成工单数最少，最后按 id 保证结果稳定
function pickWorker(db, category) {
  const candidates = workersForCategory(db, category);
  candidates.sort((a, b) => a.active_count - b.active_count || a.id - b.id);
  return candidates[0] || null;
}

function assignOrder(db, orderId, workerId, actorId, how) {
  return transaction(db, () => {
    const order = db.prepare('SELECT * FROM orders WHERE id = ?').get(orderId);
    if (!order) throw new HttpError(404, '工单不存在');
    const worker = db.prepare(`SELECT id, name FROM users WHERE id = ? AND role = 'worker'`).get(workerId);
    if (!worker) throw new HttpError(400, '维修人员不存在');
    const result = db
      .prepare(`UPDATE orders SET status = 'assigned', worker_id = ?, assigned_at = ? WHERE id = ? AND status IN ('pending', 'open')`)
      .run(workerId, Date.now(), orderId);
    if (Number(result.changes) === 0) throw new HttpError(409, '只有待派单或抢单池中的工单可以派单');
    addLog(db, orderId, actorId, how === 'auto' ? '智能派单' : '管理员指派', `维修人员：${worker.name}`);
    notify(db, workerId, orderId, 'assigned', '收到新的维修工单', `${order.order_no} · ${order.category} · ${order.description.slice(0, 30)}`);
    notify(db, order.reporter_id, orderId, 'progress', '您的报修已派单', `${order.order_no} 已派给 ${worker.name}`);
    return worker;
  });
}

function openOrder(db, orderId, actorId) {
  return transaction(db, () => {
    const order = db.prepare('SELECT * FROM orders WHERE id = ?').get(orderId);
    if (!order) throw new HttpError(404, '工单不存在');
    const result = db.prepare(`UPDATE orders SET status = 'open' WHERE id = ? AND status = 'pending'`).run(orderId);
    if (Number(result.changes) === 0) throw new HttpError(409, '只有待派单的工单可以放入抢单池');
    addLog(db, orderId, actorId, '放入抢单池', null);
    const level = order.priority === 'urgent' ? '紧急' : '普通';
    for (const w of workersForCategory(db, order.category)) {
      notify(db, w.id, orderId, 'pool', '抢单池有新工单', `${order.order_no} · ${order.category} · ${level}`);
    }
    notify(db, order.reporter_id, orderId, 'progress', '您的报修已进入抢单池', `${order.order_no} 等待维修人员接单`);
  });
}

module.exports = { listWorkersWithLoad, workersForCategory, pickWorker, assignOrder, openOrder };
