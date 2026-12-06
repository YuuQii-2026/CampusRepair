const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const multer = require('multer');
const config = require('../config');
const { HttpError } = require('./error');

fs.mkdirSync(config.uploadDir, { recursive: true });

const ALLOWED_EXT = new Set(['.jpg', '.jpeg', '.png', '.webp']);

// 落盘文件名完全由服务端生成，不使用客户端提供的文件名，避免路径穿越和重名覆盖
const storage = multer.diskStorage({
  destination: (req, file, cb) => cb(null, config.uploadDir),
  filename: (req, file, cb) => {
    const ext = path.extname(file.originalname).toLowerCase();
    cb(null, `${Date.now()}-${crypto.randomBytes(6).toString('hex')}${ext}`);
  },
});

const upload = multer({
  storage,
  limits: { fileSize: config.maxUploadMb * 1024 * 1024, files: 3 },
  fileFilter: (req, file, cb) => {
    const ext = path.extname(file.originalname).toLowerCase();
    // 部分移动端上传不带 image/* 类型，放行 octet-stream，以扩展名白名单为准
    const typeOk = file.mimetype.startsWith('image/') || file.mimetype === 'application/octet-stream';
    if (ALLOWED_EXT.has(ext) && typeOk) return cb(null, true);
    cb(new HttpError(400, '只支持 jpg、png、webp 图片'));
  },
});

module.exports = { upload };
