const config = require('../config');
const { transaction } = require('../db');
const { addLog, notify, notifyAdmins } = require('./common');

function alertOrder(db, order, type, title) {
  const body = `${order.order_no}（${order.category}）${order.priority === 'urgent' ? ' · 紧急' : ''}`;
  notifyAdmins(db, order.id, type, title, body);
  if (order.worker_id) notify(db, order.worker_id, order.id, type, title, body);
}

// 扫描未完成且尚未标记超时的工单：到达时限的 warnRatio 时发预警，超过时限则标记超时
function scan(db, now = Date.now()) {
  const rows = db
    .prepare(`SELECT * FROM orders WHERE status IN ('pending', 'open', 'assigned', 'processing') AND overdue = 0`)
    .all();
  let warned = 0;
  let overdue = 0;
  transaction(db, () => {
    for (const o of rows) {
      const warnAt = o.created_at + (o.due_at - o.created_at) * config.sla.warnRatio;
      if (now >= o.due_at) {
        db.prepare('UPDATE orders SET overdue = 1, warned = 1 WHERE id = ?').run(o.id);
        addLog(db, o.id, null, '工单超时', '已超过处理时限');
        alertOrder(db, o, 'overdue', '工单已超时');
        notify(db, o.reporter_id, o.id, 'overdue', '您的报修工单处理超时', `${o.order_no} 已提醒相关人员尽快处理`);
        overdue += 1;
      } else if (!o.warned && now >= warnAt) {
        db.prepare('UPDATE orders SET warned = 1 WHERE id = ?').run(o.id);
        addLog(db, o.id, null, '超时预警', '工单即将超时');
        alertOrder(db, o, 'warning', '工单即将超时');
        warned += 1;
      }
    }
  });
  return { warned, overdue };
}

function start(db) {
  const timer = setInterval(() => {
    try {
      scan(db);
    } catch (err) {
      console.error('SLA 扫描失败', err);
    }
  }, config.sla.scanIntervalSec * 1000);
  timer.unref();
  return timer;
}

module.exports = { scan, start };
