const fs = require('fs');
const { HttpError } = require('../middleware/error');

const STATUSES = ['pending', 'open', 'assigned', 'processing', 'done', 'reviewed'];

const ORDER_SELECT = `
  SELECT o.*, l.building, l.room,
         r.name AS reporter_name, r.phone AS reporter_phone,
         w.name AS worker_name, w.phone AS worker_phone,
         (SELECT COUNT(*) FROM order_photos p WHERE p.order_id = o.id AND p.kind = 'report') AS photo_count
  FROM orders o
  LEFT JOIN locations l ON l.id = o.location_id
  JOIN users r ON r.id = o.reporter_id
  LEFT JOIN users w ON w.id = o.worker_id`;

function withLocation(row) {
  if (!row) return row;
  const location = row.building && row.room ? `${row.building} ${row.room}` : row.location_text || '未填写';
  return { ...row, location };
}

function listOrders(db, conds = [], params = [], limit = 200) {
  const where = conds.length ? `WHERE ${conds.join(' AND ')}` : '';
  return db
    .prepare(`${ORDER_SELECT} ${where} ORDER BY o.created_at DESC LIMIT ${Number(limit)}`)
    .all(...params)
    .map(withLocation);
}

function getDetail(db, id) {
  const order = db.prepare(`${ORDER_SELECT} WHERE o.id = ?`).get(id);
  if (!order) return null;
  const photos = db
    .prepare('SELECT id, kind, path, created_at FROM order_photos WHERE order_id = ? ORDER BY id')
    .all(id)
    .map((p) => ({ id: p.id, kind: p.kind, url: `/uploads/${p.path}`, created_at: p.created_at }));
  const logs = db
    .prepare(
      `SELECT g.id, g.action, g.note, g.created_at, u.name AS actor_name
       FROM order_logs g LEFT JOIN users u ON u.id = g.actor_id
       WHERE g.order_id = ? ORDER BY g.id`
    )
    .all(id);
  const materials = db
    .prepare(
      `SELECT m.name, m.unit, om.quantity
       FROM order_materials om JOIN materials m ON m.id = om.material_id
       WHERE om.order_id = ? ORDER BY om.id`
    )
    .all(id);
  const review = db.prepare('SELECT rating, comment, created_at FROM reviews WHERE order_id = ?').get(id) || null;
  return { ...withLocation(order), photos, logs, materials, review };
}

// 报修人只能看自己的工单；维修人员能看分给自己的和抢单池中的；管理员全部可见
function canView(user, order) {
  if (user.role === 'admin') return true;
  if (user.role === 'reporter') return order.reporter_id === user.id;
  return order.worker_id === user.id || order.status === 'open';
}

function deleteFiles(paths) {
  for (const p of paths) {
    try {
      fs.unlinkSync(p);
    } catch {
      // 文件可能已经不存在
    }
  }
}

// 坐标可选；传了就必须落在合法范围内
function optionalCoord(value, min, max, label) {
  if (value === undefined || value === null || value === '') return null;
  const n = Number(value);
  if (!Number.isFinite(n) || n < min || n > max) throw new HttpError(400, `${label}不合法`);
  return n;
}

module.exports = { STATUSES, listOrders, getDetail, canView, deleteFiles, optionalCoord };
