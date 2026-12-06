const express = require('express');
const { parseId } = require('../services/common');

const router = express.Router();

router.get('/', (req, res) => {
  const db = req.app.locals.db;
  const notifications = db
    .prepare('SELECT id, order_id, type, title, body, is_read, created_at FROM notifications WHERE user_id = ? ORDER BY id DESC LIMIT 100')
    .all(req.user.id);
  const { c } = db.prepare('SELECT COUNT(*) AS c FROM notifications WHERE user_id = ? AND is_read = 0').get(req.user.id);
  res.json({ notifications, unread: c });
});

router.post('/read', (req, res) => {
  req.app.locals.db.prepare('UPDATE notifications SET is_read = 1 WHERE user_id = ?').run(req.user.id);
  res.json({ ok: true });
});

router.post('/:id/read', (req, res) => {
  const id = parseId(req.params.id);
  req.app.locals.db.prepare('UPDATE notifications SET is_read = 1 WHERE id = ? AND user_id = ?').run(id, req.user.id);
  res.json({ ok: true });
});

module.exports = router;
