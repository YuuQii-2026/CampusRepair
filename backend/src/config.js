const path = require('path');
const fs = require('fs');
const { randomBytes } = require('crypto');

// 轻量读取本地 .env，避免为演示环境额外引入依赖；已有进程环境变量优先。
const envFile = path.join(__dirname, '..', '.env');
if (fs.existsSync(envFile)) {
  for (const line of fs.readFileSync(envFile, 'utf8').split(/\r?\n/)) {
    const match = line.match(/^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$/);
    if (!match || match[1].startsWith('#') || process.env[match[1]]) continue;
    process.env[match[1]] = match[2].replace(/^(['"])(.*)\1$/, '$2');
  }
}

const num = (value, fallback) => {
  const n = Number(value);
  return Number.isFinite(n) && n > 0 ? n : fallback;
};

module.exports = {
  port: num(process.env.PORT, 3000),
  // 未配置持久密钥时，每次启动生成新密钥，旧会话需重新登录。
  jwtSecret: process.env.JWT_SECRET || randomBytes(32).toString('base64url'),
  jwtExpiresIn: process.env.JWT_EXPIRES_IN || '7d',
  dbFile: process.env.DB_FILE || path.join(__dirname, '..', 'data', 'repair.db'),
  uploadDir: process.env.UPLOAD_DIR || path.join(__dirname, '..', 'uploads'),
  maxUploadMb: num(process.env.MAX_UPLOAD_MB, 8),
  categories: ['水电', '门窗', '家具', '网络', '空调', '照明', '其他'],
  vision: {
    apiUrl: process.env.VISION_API_URL || 'https://api.deepseek.com/chat/completions',
    apiKey: process.env.VISION_API_KEY || process.env.DEEPSEEK_API_KEY || '',
    model: process.env.VISION_MODEL || 'deepseek-flash',
    timeoutMs: num(process.env.VISION_TIMEOUT_MS, 30000),
  },
  // 工单超时规则（分钟）。演示时可把 SLA_URGENT_MIN / SLA_NORMAL_MIN 调小到 1~2 分钟
  sla: {
    urgentMinutes: num(process.env.SLA_URGENT_MIN, 120),
    normalMinutes: num(process.env.SLA_NORMAL_MIN, 1440),
    warnRatio: num(process.env.SLA_WARN_RATIO, 0.8),
    scanIntervalSec: num(process.env.SLA_SCAN_SEC, 60),
  },
};
