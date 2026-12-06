const config = require('../config');
const { HttpError } = require('../middleware/error');

function addLog(db, orderId, actorId, action, note) {
  db.prepare('INSERT INTO order_logs (order_id, actor_id, action, note, created_at) VALUES (?,?,?,?,?)')
    .run(orderId, actorId ?? null, action, note ?? null, Date.now());
}

function notify(db, userId, orderId, type, title, body) {
  db.prepare('INSERT INTO notifications (user_id, order_id, type, title, body, is_read, created_at) VALUES (?,?,?,?,?,0,?)')
    .run(userId, orderId ?? null, type, title, body ?? null, Date.now());
}

function notifyAdmins(db, orderId, type, title, body) {
  for (const admin of db.prepare("SELECT id FROM users WHERE role = 'admin'").all()) {
    notify(db, admin.id, orderId, type, title, body);
  }
}

function slaMinutes(priority) {
  return priority === 'urgent' ? config.sla.urgentMinutes : config.sla.normalMinutes;
}

// 单号形如 R202611020001：日期 + 当日序号。须在事务内调用，避免并发取到相同序号
function genOrderNo(db) {
  const d = new Date();
  const p = (n) => String(n).padStart(2, '0');
  const prefix = `R${d.getFullYear()}${p(d.getMonth() + 1)}${p(d.getDate())}`;
  const { c } = db.prepare('SELECT COUNT(*) AS c FROM orders WHERE order_no LIKE ?').get(`${prefix}%`);
  return `${prefix}${String(c + 1).padStart(4, '0')}`;
}

function parseId(value) {
  const n = Number(value);
  if (!Number.isInteger(n) || n <= 0) throw new HttpError(400, '参数不合法');
  return n;
}

module.exports = { addLog, notify, notifyAdmins, slaMinutes, genOrderNo, parseId };
