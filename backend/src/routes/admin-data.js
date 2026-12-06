const express = require('express');
const bcrypt = require('bcryptjs');
const { HttpError } = require('../middleware/error');
const { transaction } = require('../db');

const router = express.Router();

// The console deliberately exposes only operational fields. Password hashes and
// raw database internals never leave this route.
const TABLES = {
  users: {
    label: '用户',
    table: 'users',
    id: 'id',
    columns: ['id', 'username', 'name', 'role', 'phone', 'skill', 'created_at'],
    search: ['username', 'name', 'phone', 'role', 'skill'],
    editable: ['name', 'phone', 'skill'],
    order: 'id DESC',
  },
  locations: {
    label: '位置',
    table: 'locations',
    id: 'id',
    columns: ['id', 'building', 'room'],
    search: ['building', 'room'],
    editable: ['building', 'room'],
    order: 'id DESC',
  },
  materials: {
    label: '耗材',
    table: 'materials',
    id: 'id',
    columns: ['id', 'name', 'unit'],
    search: ['name', 'unit'],
    editable: ['name', 'unit'],
    order: 'id DESC',
  },
  orders: {
    label: '工单',
    table: 'orders',
    id: 'id',
    columns: ['id', 'order_no', 'reporter_id', 'worker_id', 'location_id', 'location_text', 'lat', 'lng', 'category', 'description', 'priority', 'status', 'ai_category', 'ai_confidence', 'ai_summary', 'overdue', 'warned', 'urge_count', 'created_at', 'assigned_at', 'started_at', 'done_at', 'due_at'],
    search: ['order_no', 'category', 'description', 'location_text', 'status', 'priority'],
    editable: ['category', 'description', 'priority', 'location_text'],
    order: 'created_at DESC',
  },
  order_logs: {
    label: '工单日志',
    table: 'order_logs',
    id: 'id',
    columns: ['id', 'order_id', 'actor_id', 'action', 'note', 'created_at'],
    search: ['action', 'note'],
    editable: [],
    order: 'created_at DESC',
  },
  order_photos: {
    label: '工单照片',
    table: 'order_photos',
    id: 'id',
    columns: ['id', 'order_id', 'kind', 'path', 'created_at'],
    search: ['kind', 'path'],
    editable: [],
    order: 'created_at DESC',
  },
  order_materials: {
    label: '工单耗材',
    table: 'order_materials',
    id: 'id',
    columns: ['id', 'order_id', 'material_id', 'quantity', 'created_at'],
    search: ['order_id', 'material_id'],
    editable: [],
    order: 'created_at DESC',
  },
  attendance: {
    label: '现场签到',
    table: 'attendance',
    id: 'id',
    columns: ['id', 'worker_id', 'order_id', 'lat', 'lng', 'created_at'],
    search: ['worker_id', 'order_id'],
    editable: [],
    order: 'created_at DESC',
  },
  reviews: {
    label: '评价',
    table: 'reviews',
    id: 'id',
    columns: ['id', 'order_id', 'reporter_id', 'worker_id', 'rating', 'comment', 'created_at'],
    search: ['comment', 'rating'],
    editable: [],
    order: 'created_at DESC',
  },
  notifications: {
    label: '通知',
    table: 'notifications',
    id: 'id',
    columns: ['id', 'user_id', 'order_id', 'type', 'title', 'body', 'is_read', 'created_at'],
    search: ['type', 'title', 'body'],
    editable: ['title', 'body', 'is_read'],
    order: 'created_at DESC',
  },
  admin_audit: {
    label: '管理操作日志', table: 'admin_audit', id: 'id',
    columns: ['id', 'actor_id', 'actor_name', 'action', 'target_table', 'target_id', 'fields', 'created_at'],
    search: ['actor_name', 'action', 'target_table', 'target_id'], editable: [], order: 'id DESC', readonly: true,
  },
};

function fieldsFor(db, meta) {
  if (meta.readonly) return [];
  return db.prepare(`PRAGMA table_info(${meta.table})`).all()
    .filter((field) => field.name !== meta.id && field.name !== 'password_hash')
    .map((field) => ({ name: field.name, type: field.type, required: Boolean(field.notnull), defaultValue: field.dflt_value }));
}

function parseRecord(db, meta, body, creating) {
  if (!body || typeof body !== 'object' || Array.isArray(body)) throw new HttpError(400, '请求数据不合法');
  const fields = fieldsFor(db, meta);
  const allowed = new Set(fields.map((field) => field.name));
  const keys = Object.keys(body);
  if (keys.some((key) => !allowed.has(key) && !(meta.table === 'users' && key === 'password'))) throw new HttpError(400, '包含不可修改的字段');
  const values = {};
  for (const field of fields) {
    let value = body[field.name];
    if (creating && value === undefined && field.name === 'created_at') value = Date.now();
    if (value === undefined) continue;
    if (value === '' || value === null) {
      if (field.required) throw new HttpError(400, `${field.name} 不能为空`);
      values[field.name] = null;
      continue;
    }
    if (typeof value !== 'string' && typeof value !== 'number') throw new HttpError(400, `${field.name} 格式不合法`);
    if (field.type === 'INTEGER' || field.type === 'REAL') {
      value = Number(value);
      if (!Number.isFinite(value) || (field.type === 'INTEGER' && !Number.isSafeInteger(value))) throw new HttpError(400, `${field.name} 必须是有效数字`);
    } else {
      value = String(value);
      if (field.required && !value.trim()) throw new HttpError(400, `${field.name} 不能为空`);
    }
    values[field.name] = value;
  }
  if (creating) {
    for (const field of fields) if (field.required && field.defaultValue === null && values[field.name] === undefined) throw new HttpError(400, `请填写 ${field.name}`);
  }
  if (meta.table === 'users') {
    if (values.username !== undefined && !/^[A-Za-z0-9_]{3,20}$/.test(values.username)) throw new HttpError(400, '账号需为 3~20 位字母、数字或下划线');
    if (values.role !== undefined && !['admin', 'worker', 'reporter'].includes(values.role)) throw new HttpError(400, '用户角色不合法');
    if (creating || body.password !== undefined) {
      if (typeof body.password !== 'string' || body.password.length < 6) throw new HttpError(400, '密码至少 6 位');
      if (Buffer.byteLength(body.password, 'utf8') > 72) throw new HttpError(400, '密码长度不能超过 72 字节');
      values.password_hash = bcrypt.hashSync(body.password, 10);
    }
  }
  for (const name of ['overdue', 'warned', 'is_read']) if (values[name] !== undefined && ![0, 1].includes(values[name])) throw new HttpError(400, `${name} 必须为 0 或 1`);
  if (values.lat != null && (values.lat < -90 || values.lat > 90)) throw new HttpError(400, '纬度超出范围');
  if (values.lng != null && (values.lng < -180 || values.lng > 180)) throw new HttpError(400, '经度超出范围');
  if (!Object.keys(values).length) throw new HttpError(400, '没有可修改的字段');
  return values;
}

function recordId(value) {
  if (!/^[1-9]\d*$/.test(value) || !Number.isSafeInteger(Number(value))) throw new HttpError(400, '记录编号不合法');
  return Number(value);
}

function audit(db, req, action, table, id, fields) {
  db.prepare('INSERT INTO admin_audit (actor_id, actor_name, action, target_table, target_id, fields, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)')
    .run(req.user.id, req.user.username, action, table, id, JSON.stringify(fields.map((field) => field === 'password_hash' ? 'password' : field)), Date.now());
}

function protectLastAdmin(db, meta, row, values, deleting) {
  if (meta.table === 'users' && row.role === 'admin' && (deleting || (values.role !== undefined && values.role !== 'admin'))) {
    if (db.prepare("SELECT COUNT(*) AS count FROM users WHERE role = 'admin'").get().count <= 1) throw new HttpError(409, '须保留至少一名管理员');
  }
}

function writeError(error) {
  if (/FOREIGN KEY constraint failed/.test(error.message)) throw new HttpError(409, '存在关联数据或关联编号不存在，请先处理关联记录');
  if (/UNIQUE constraint failed/.test(error.message)) throw new HttpError(409, '记录与已有数据重复');
  if (/CHECK constraint failed|NOT NULL constraint failed|datatype mismatch/.test(error.message)) throw new HttpError(400, '字段不符合数据库约束');
  throw error;
}

function configFor(name) {
  const config = Object.hasOwn(TABLES, name) && TABLES[name];
  if (!config) throw new HttpError(404, '数据表不存在');
  return config;
}

function asLimit(value) {
  const parsed = Number.parseInt(value, 10);
  return Number.isFinite(parsed) ? Math.min(Math.max(parsed, 1), 200) : 50;
}

function asOffset(value) {
  const parsed = Number.parseInt(value, 10);
  return Number.isFinite(parsed) ? Math.max(parsed, 0) : 0;
}

function normalizeValue(value, column) {
  if (value === '' || value === undefined) return null;
  if (column === 'is_read' && (value === '0' || value === '1')) return Number(value);
  return value;
}

router.get('/catalog', (req, res) => {
  const db = req.app.locals.db;
  const tables = Object.entries(TABLES).map(([key, meta]) => ({
    key,
    label: meta.label,
    columns: meta.columns,
    editable: fieldsFor(db, meta).map((field) => field.name),
    readonly: Boolean(meta.readonly),
    count: db.prepare(`SELECT COUNT(*) AS count FROM ${meta.table}`).get().count,
  }));
  res.json({ tables });
});

router.get('/export/:table', (req, res) => {
  const meta = configFor(req.params.table);
  const rows = req.app.locals.db.prepare(`SELECT ${meta.columns.join(', ')} FROM ${meta.table} ORDER BY ${meta.order}`).all();
  res.json({ table: req.params.table, columns: meta.columns, rows });
});

router.get('/:table', (req, res) => {
  const meta = configFor(req.params.table);
  const db = req.app.locals.db;
  const q = String(req.query.q || '').trim().slice(0, 100);
  const limit = asLimit(req.query.limit);
  const offset = asOffset(req.query.offset);
  const params = [];
  let where = '';
  if (q) {
    where = `WHERE ${meta.search.map((column) => `CAST(${column} AS TEXT) LIKE ?`).join(' OR ')}`;
    params.push(...meta.search.map(() => `%${q}%`));
  }
  const total = db.prepare(`SELECT COUNT(*) AS count FROM ${meta.table} ${where}`).get(...params).count;
  const rows = db.prepare(`SELECT ${meta.columns.join(', ')} FROM ${meta.table} ${where} ORDER BY ${meta.order} LIMIT ? OFFSET ?`).all(...params, limit, offset);
  const fields = fieldsFor(db, meta);
  res.json({ table: req.params.table, label: meta.label, columns: meta.columns, editable: fields.map((field) => field.name), fields, readonly: Boolean(meta.readonly), rows, total, limit, offset });
});

router.patch('/:table/:id', (req, res) => {
  const meta = configFor(req.params.table);
  if (meta.readonly) throw new HttpError(403, '管理操作日志为只读');
  const id = recordId(req.params.id);
  const db = req.app.locals.db;
  const changes = parseRecord(db, meta, req.body, false);
  try {
    transaction(db, () => {
      const row = db.prepare(`SELECT * FROM ${meta.table} WHERE ${meta.id} = ?`).get(id);
      if (!row) throw new HttpError(404, '记录不存在');
      protectLastAdmin(db, meta, row, changes, false);
      const set = Object.keys(changes).map((column) => `${column} = ?`).join(', ');
      db.prepare(`UPDATE ${meta.table} SET ${set} WHERE ${meta.id} = ?`).run(...Object.values(changes), id);
      audit(db, req, 'update', meta.table, id, Object.keys(changes));
    });
  } catch (error) { writeError(error); }
  res.json({ row: db.prepare(`SELECT ${meta.columns.join(', ')} FROM ${meta.table} WHERE ${meta.id} = ?`).get(id) });
});

router.post('/:table', (req, res) => {
  const meta = configFor(req.params.table);
  if (meta.readonly) throw new HttpError(403, '管理操作日志为只读');
  const db = req.app.locals.db;
  const values = parseRecord(db, meta, req.body, true);
  let id;
  try {
    transaction(db, () => {
      const columns = Object.keys(values);
      const result = db.prepare(`INSERT INTO ${meta.table} (${columns.join(', ')}) VALUES (${columns.map(() => '?').join(', ')})`).run(...Object.values(values));
      id = Number(result.lastInsertRowid);
      audit(db, req, 'create', meta.table, id, columns);
    });
  } catch (error) { writeError(error); }
  res.status(201).json({ row: db.prepare(`SELECT ${meta.columns.join(', ')} FROM ${meta.table} WHERE ${meta.id} = ?`).get(id) });
});

router.delete('/:table/:id', (req, res) => {
  const meta = configFor(req.params.table);
  if (meta.readonly) throw new HttpError(403, '管理操作日志为只读');
  const id = recordId(req.params.id);
  const db = req.app.locals.db;
  try {
    transaction(db, () => {
      const row = db.prepare(`SELECT * FROM ${meta.table} WHERE ${meta.id} = ?`).get(id);
      if (!row) throw new HttpError(404, '记录不存在');
      protectLastAdmin(db, meta, row, {}, true);
      db.prepare(`DELETE FROM ${meta.table} WHERE ${meta.id} = ?`).run(id);
      audit(db, req, 'delete', meta.table, id, []);
    });
  } catch (error) { writeError(error); }
  res.json({ ok: true });
});

module.exports = router;
