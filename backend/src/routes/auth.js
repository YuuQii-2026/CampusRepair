const express = require('express');
const bcrypt = require('bcryptjs');
const { sign, authRequired } = require('../middleware/auth');
const { HttpError } = require('../middleware/error');

const router = express.Router();

const publicUser = (u) => ({
  id: u.id,
  username: u.username,
  name: u.name,
  role: u.role,
  phone: u.phone,
  skill: u.skill,
});

router.post('/login', (req, res) => {
  const { username, password } = req.body || {};
  if (!username || !password) throw new HttpError(400, '请输入账号和密码');
  const user = req.app.locals.db.prepare('SELECT * FROM users WHERE username = ?').get(String(username));
  if (!user || !bcrypt.compareSync(String(password), user.password_hash)) {
    throw new HttpError(401, '账号或密码错误');
  }
  res.json({ token: sign(user), user: publicUser(user) });
});

// 自助注册只能得到报修人角色；维修人员和管理员账号由管理员或种子数据创建
router.post('/register', (req, res) => {
  const { username, password, name, phone } = req.body || {};
  if (!/^[A-Za-z0-9_]{3,20}$/.test(String(username || ''))) {
    throw new HttpError(400, '账号需为 3~20 位字母、数字或下划线');
  }
  if (String(password || '').length < 6) throw new HttpError(400, '密码至少 6 位');
  if (!String(name || '').trim()) throw new HttpError(400, '请填写姓名');

  const db = req.app.locals.db;
  if (db.prepare('SELECT 1 AS x FROM users WHERE username = ?').get(username)) {
    throw new HttpError(409, '账号已存在');
  }
  const result = db
    .prepare('INSERT INTO users (username, password_hash, name, role, phone, created_at) VALUES (?,?,?,?,?,?)')
    .run(username, bcrypt.hashSync(String(password), 10), String(name).trim(), 'reporter', phone ? String(phone) : null, Date.now());
  const user = db.prepare('SELECT * FROM users WHERE id = ?').get(result.lastInsertRowid);
  res.status(201).json({ token: sign(user), user: publicUser(user) });
});

router.get('/me', authRequired, (req, res) => {
  res.json({ user: req.user });
});

module.exports = router;
