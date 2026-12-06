const fs = require('fs');
const path = require('path');
const { DatabaseSync } = require('node:sqlite');
const bcrypt = require('bcryptjs');

const SCHEMA = `
CREATE TABLE IF NOT EXISTS users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  username TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  name TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('reporter','worker','admin')),
  phone TEXT,
  skill TEXT,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS locations (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  building TEXT NOT NULL,
  room TEXT NOT NULL,
  UNIQUE (building, room)
);

CREATE TABLE IF NOT EXISTS orders (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  order_no TEXT NOT NULL UNIQUE,
  reporter_id INTEGER NOT NULL REFERENCES users(id),
  worker_id INTEGER REFERENCES users(id),
  location_id INTEGER REFERENCES locations(id),
  location_text TEXT,
  lat REAL,
  lng REAL,
  category TEXT NOT NULL,
  description TEXT NOT NULL,
  priority TEXT NOT NULL DEFAULT 'normal' CHECK (priority IN ('normal','urgent')),
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','open','assigned','processing','done','reviewed')),
  ai_category TEXT,
  ai_confidence REAL,
  ai_summary TEXT,
  overdue INTEGER NOT NULL DEFAULT 0,
  warned INTEGER NOT NULL DEFAULT 0,
  urge_count INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL,
  assigned_at INTEGER,
  started_at INTEGER,
  done_at INTEGER,
  due_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_orders_status ON orders(status);
CREATE INDEX IF NOT EXISTS idx_orders_reporter ON orders(reporter_id);
CREATE INDEX IF NOT EXISTS idx_orders_worker ON orders(worker_id);

CREATE TABLE IF NOT EXISTS order_photos (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  order_id INTEGER NOT NULL REFERENCES orders(id),
  kind TEXT NOT NULL CHECK (kind IN ('report','repair')),
  path TEXT NOT NULL,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS order_logs (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  order_id INTEGER NOT NULL REFERENCES orders(id),
  actor_id INTEGER REFERENCES users(id),
  action TEXT NOT NULL,
  note TEXT,
  created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_logs_order ON order_logs(order_id);

CREATE TABLE IF NOT EXISTS materials (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL UNIQUE,
  unit TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS order_materials (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  order_id INTEGER NOT NULL REFERENCES orders(id),
  material_id INTEGER NOT NULL REFERENCES materials(id),
  quantity INTEGER NOT NULL CHECK (quantity > 0),
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS attendance (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  worker_id INTEGER NOT NULL REFERENCES users(id),
  order_id INTEGER NOT NULL REFERENCES orders(id),
  lat REAL,
  lng REAL,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS reviews (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  order_id INTEGER NOT NULL UNIQUE REFERENCES orders(id),
  reporter_id INTEGER NOT NULL REFERENCES users(id),
  worker_id INTEGER NOT NULL REFERENCES users(id),
  rating INTEGER NOT NULL CHECK (rating BETWEEN 1 AND 5),
  comment TEXT,
  created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS notifications (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL REFERENCES users(id),
  order_id INTEGER REFERENCES orders(id),
  type TEXT NOT NULL,
  title TEXT NOT NULL,
  body TEXT,
  is_read INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_notifications_user ON notifications(user_id, is_read);

CREATE TABLE IF NOT EXISTS admin_audit (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  actor_id INTEGER NOT NULL,
  actor_name TEXT NOT NULL,
  action TEXT NOT NULL,
  target_table TEXT NOT NULL,
  target_id INTEGER NOT NULL,
  fields TEXT NOT NULL,
  created_at INTEGER NOT NULL
);
`;

// 在一个事务内执行 fn；抛出异常时回滚。fn 必须是同步函数。
function transaction(db, fn) {
  db.exec('BEGIN');
  try {
    const result = fn();
    db.exec('COMMIT');
    return result;
  } catch (err) {
    db.exec('ROLLBACK');
    throw err;
  }
}

// 演示数据：所有演示账号的密码均为 123456，仅用于本地演示
function seedData(db) {
  const { c } = db.prepare('SELECT COUNT(*) AS c FROM users').get();
  if (c > 0) return;

  const t = Date.now();
  const hash = bcrypt.hashSync('123456', 10);
  const addUser = db.prepare(
    'INSERT INTO users (username, password_hash, name, role, phone, skill, created_at) VALUES (?,?,?,?,?,?,?)'
  );
  const users = [
    ['student1', '张同学', 'reporter', '13800000001', null],
    ['teacher1', '李老师', 'reporter', '13800000002', null],
    ['worker1', '王师傅', 'worker', '13900000001', '水电,照明'],
    ['worker2', '赵师傅', 'worker', '13900000002', '门窗,家具'],
    ['worker3', '陈师傅', 'worker', '13900000003', '网络,空调'],
    ['admin', '系统管理员', 'admin', '13700000001', null],
  ];

  const addLocation = db.prepare('INSERT INTO locations (building, room) VALUES (?,?)');
  const rooms = [];
  for (const b of ['1号宿舍楼', '2号宿舍楼']) {
    for (const floor of [1, 2, 3]) {
      for (let n = 1; n <= 4; n++) {
        rooms.push([b, `${floor}0${n}`]);
      }
    }
  }
  for (const b of ['教学楼A', '教学楼B']) {
    for (const floor of [1, 2, 3]) {
      for (let n = 1; n <= 3; n++) {
        rooms.push([b, `${floor}0${n}`]);
      }
    }
  }
  rooms.push(['图书馆', '大厅'], ['图书馆', '自习室']);

  const addMaterial = db.prepare('INSERT INTO materials (name, unit) VALUES (?,?)');
  const materials = [
    ['水龙头', '个'], ['PVC水管', '米'], ['LED灯管', '支'], ['开关面板', '个'], ['门锁', '把'],
    ['合页', '个'], ['网线', '米'], ['水晶头', '个'], ['空调滤网', '张'], ['螺丝', '包'],
  ];

  transaction(db, () => {
    for (const [username, name, role, phone, skill] of users) {
      addUser.run(username, hash, name, role, phone, skill, t);
    }
    for (const [b, r] of rooms) addLocation.run(b, r);
    for (const [name, unit] of materials) addMaterial.run(name, unit);
  });
}

// file 传 ':memory:' 可得到内存库（测试用）；seed 为 true 时写入演示数据
function createDatabase(file, { seed = false } = {}) {
  if (file !== ':memory:') fs.mkdirSync(path.dirname(file), { recursive: true });
  const db = new DatabaseSync(file);
  db.exec('PRAGMA journal_mode = WAL');
  db.exec('PRAGMA foreign_keys = ON');
  db.exec(SCHEMA);
  try { db.exec('ALTER TABLE orders ADD COLUMN ai_summary TEXT'); } catch (_) { /* 已存在 */ }
  if (seed) seedData(db);
  return db;
}

module.exports = { createDatabase, transaction };
