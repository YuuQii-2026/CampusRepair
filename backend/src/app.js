const express = require('express');
const cors = require('cors');
const path = require('path');
const config = require('./config');
const { notFound, errorHandler } = require('./middleware/error');
const { authRequired, requireRole } = require('./middleware/auth');

// db 由调用方传入，测试时可以用内存库
function createApp(db) {
  const app = express();
  app.locals.db = db;
  app.use(cors());
  app.use(express.json({ limit: '1mb' }));
  // 照片文件名由服务端随机生成，演示环境下直接静态托管
  app.use('/uploads', express.static(config.uploadDir));
  app.use('/admin-console', express.static(path.join(__dirname, '..', 'public', 'admin')));

  app.get('/health', (req, res) => res.json({ ok: true, time: Date.now() }));
  app.use('/auth', require('./routes/auth'));
  app.use('/meta', authRequired, require('./routes/meta'));
  app.use('/orders', authRequired, require('./routes/orders'));
  app.use('/worker', authRequired, requireRole('worker'), require('./routes/worker'));
  app.use('/admin', authRequired, requireRole('admin'), require('./routes/admin'));
  app.use('/admin/data', authRequired, requireRole('admin'), require('./routes/admin-data'));
  app.use('/notifications', authRequired, require('./routes/notifications'));

  app.use(notFound);
  app.use(errorHandler);
  return app;
}

module.exports = { createApp };
