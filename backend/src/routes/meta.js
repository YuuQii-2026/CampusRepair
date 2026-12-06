const express = require('express');
const fs = require('fs');
const config = require('../config');
const { upload } = require('../middleware/upload');
const { classifyWithImages } = require('../services/classifier');

const router = express.Router();

router.get('/', (req, res) => {
  const db = req.app.locals.db;
  const locations = db.prepare('SELECT id, building, room FROM locations ORDER BY building, room').all();
  const buildings = [];
  const index = new Map();
  for (const l of locations) {
    if (!index.has(l.building)) {
      const entry = { building: l.building, rooms: [] };
      index.set(l.building, entry);
      buildings.push(entry);
    }
    index.get(l.building).rooms.push({ id: l.id, room: l.room });
  }
  const materials = db.prepare('SELECT id, name, unit FROM materials ORDER BY id').all();
  res.json({ categories: config.categories, buildings, materials });
});

// 故障初步分类：有视觉模型配置时读取照片内容，否则回退到文字和文件名规则。
router.post('/classify', upload.array('photos', 3), async (req, res) => {
  const body = req.body || {};
  const text = String(body.text || '').slice(0, 500);
  const rawNames = Array.isArray(body.fileNames) ? body.fileNames : (body.fileNames ? [body.fileNames] : []);
  const fileNames = rawNames.slice(0, 3).map(String);
  const files = req.files || [];
  try {
    const imageFiles = files.map((file) => ({ ...file, buffer: fs.readFileSync(file.path) }));
    res.json(await classifyWithImages({ text, fileNames, files: imageFiles }));
  } finally {
    for (const file of files) fs.rmSync(file.path, { force: true });
  }
});

module.exports = router;
