const config = require('./config');
const { createDatabase } = require('./db');
const { createApp } = require('./app');
const sla = require('./services/sla');

const db = createDatabase(config.dbFile, { seed: true });
const app = createApp(db);
sla.start(db);

app.listen(config.port, '0.0.0.0', () => {
  console.log(`智慧校园报修系统后端已启动：http://0.0.0.0:${config.port}`);
  console.log(`数据库：${config.dbFile}`);
  console.log(`SLA：紧急 ${config.sla.urgentMinutes} 分钟 / 普通 ${config.sla.normalMinutes} 分钟，每 ${config.sla.scanIntervalSec} 秒扫描一次`);
});
