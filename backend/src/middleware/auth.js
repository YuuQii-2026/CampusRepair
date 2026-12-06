const jwt = require('jsonwebtoken');
const { createHmac } = require('crypto');
const config = require('../config');

function passwordVersion(hash) {
  return createHmac('sha256', config.jwtSecret).update(hash).digest('hex');
}

function sign(user) {
  return jwt.sign({ id: user.id, role: user.role, pv: passwordVersion(user.password_hash) }, config.jwtSecret, {
    algorithm: 'HS256',
    expiresIn: config.jwtExpiresIn,
  });
}

function authRequired(req, res, next) {
  const header = req.headers.authorization || '';
  const token = header.startsWith('Bearer ') ? header.slice(7) : null;
  if (!token) return res.status(401).json({ error: '未登录' });
  let payload;
  try {
    payload = jwt.verify(token, config.jwtSecret, { algorithms: ['HS256'] });
  } catch {
    return res.status(401).json({ error: '登录已过期，请重新登录' });
  }
  // 每次请求都回查用户表，角色以数据库为准，不信任令牌里携带的角色
  const user = req.app.locals.db
    .prepare('SELECT id, username, name, role, phone, skill, password_hash FROM users WHERE id = ?')
    .get(payload.id);
  if (!user) return res.status(401).json({ error: '用户不存在' });
  if (payload.pv !== passwordVersion(user.password_hash)) return res.status(401).json({ error: '登录已过期，请重新登录' });
  delete user.password_hash;
  req.user = user;
  next();
}

function requireRole(...roles) {
  return (req, res, next) => {
    if (!roles.includes(req.user.role)) return res.status(403).json({ error: '无权限访问' });
    next();
  };
}

module.exports = { sign, authRequired, requireRole };
