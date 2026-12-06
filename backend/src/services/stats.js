const { HttpError } = require('../middleware/error');
const { STATUSES } = require('./orders');

function overview(db) {
  const byStatus = Object.fromEntries(STATUSES.map((s) => [s, 0]));
  for (const r of db.prepare('SELECT status, COUNT(*) AS c FROM orders GROUP BY status').all()) {
    byStatus[r.status] = r.c;
  }
  const total = Object.values(byStatus).reduce((a, b) => a + b, 0);
  const start = new Date();
  start.setHours(0, 0, 0, 0);
  const todayNew = db.prepare('SELECT COUNT(*) AS c FROM orders WHERE created_at >= ?').get(start.getTime()).c;
  const overdueActive = db
    .prepare(`SELECT COUNT(*) AS c FROM orders WHERE overdue = 1 AND status IN ('pending', 'open', 'assigned', 'processing')`)
    .get().c;
  const overdueTotal = db.prepare('SELECT COUNT(*) AS c FROM orders WHERE overdue = 1').get().c;
  const avgRating = db.prepare('SELECT ROUND(AVG(rating), 2) AS v FROM reviews').get().v;
  return { total, byStatus, todayNew, overdueActive, overdueTotal, avgRating };
}

// by 只能取白名单里的键；用 hasOwn 判断，避免 constructor、__proto__ 之类原型上的键混进 SQL
const DAMAGE_DIMENSIONS = {
  building: `COALESCE(l.building, '其他位置')`,
  category: 'o.category',
  month: `strftime('%Y-%m', o.created_at / 1000, 'unixepoch', 'localtime')`,
};

function damageFrequency(db, by) {
  if (!Object.hasOwn(DAMAGE_DIMENSIONS, by)) throw new HttpError(400, 'by 只能是 building、category 或 month');
  const orderBy = by === 'month' ? 'label ASC' : 'total DESC, label ASC';
  return db
    .prepare(
      `SELECT ${DAMAGE_DIMENSIONS[by]} AS label, COUNT(*) AS total
       FROM orders o LEFT JOIN locations l ON l.id = o.location_id
       GROUP BY label ORDER BY ${orderBy}`
    )
    .all();
}

// 维修人员绩效与考勤。超时率 = 超时工单数 / (已完成 + 处理中工单数)
function workerPerformance(db) {
  const rows = db
    .prepare(
      `SELECT u.id, u.name, u.phone, u.skill,
         (SELECT COUNT(*) FROM orders o WHERE o.worker_id = u.id AND o.status IN ('done', 'reviewed')) AS done_count,
         (SELECT COUNT(*) FROM orders o WHERE o.worker_id = u.id AND o.status IN ('assigned', 'processing')) AS active_count,
         (SELECT ROUND(AVG((o.done_at - o.assigned_at) / 60000.0), 1) FROM orders o WHERE o.worker_id = u.id AND o.done_at IS NOT NULL) AS avg_minutes,
         (SELECT ROUND(AVG(r.rating), 2) FROM reviews r WHERE r.worker_id = u.id) AS avg_rating,
         (SELECT COUNT(*) FROM orders o WHERE o.worker_id = u.id AND o.overdue = 1) AS overdue_count,
         (SELECT COUNT(*) FROM attendance a WHERE a.worker_id = u.id) AS checkin_count,
         (SELECT COUNT(DISTINCT date(a.created_at / 1000, 'unixepoch', 'localtime')) FROM attendance a WHERE a.worker_id = u.id) AS checkin_days,
         (SELECT MAX(a.created_at) FROM attendance a WHERE a.worker_id = u.id) AS last_checkin
       FROM users u WHERE u.role = 'worker' ORDER BY done_count DESC, u.id`
    )
    .all();
  return rows.map((r) => {
    const handled = r.done_count + r.active_count;
    return { ...r, overdue_rate: handled ? Number((r.overdue_count / handled).toFixed(2)) : 0 };
  });
}

module.exports = { overview, damageFrequency, workerPerformance };
