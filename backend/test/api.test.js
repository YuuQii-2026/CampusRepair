const { describe, it, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');

// 必须先于 config 加载，让上传的照片落到临时目录
process.env.UPLOAD_DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'repair-test-'));

const { createDatabase } = require('../src/db');
const { createApp } = require('../src/app');
const { classify } = require('../src/services/classifier');
const sla = require('../src/services/sla');

let db;
let server;
let base;
const tokens = {};

async function call(method, url, { token, json, form } = {}) {
  const headers = {};
  if (token) headers.authorization = `Bearer ${token}`;
  let body;
  if (json !== undefined) {
    headers['content-type'] = 'application/json';
    body = JSON.stringify(json);
  }
  if (form) body = form;
  const res = await fetch(base + url, { method, headers, body });
  const text = await res.text();
  let data;
  try {
    data = JSON.parse(text);
  } catch {
    data = text;
  }
  return { status: res.status, body: data };
}

async function login(username) {
  const r = await call('POST', '/auth/login', { json: { username, password: '123456' } });
  assert.equal(r.status, 200);
  return r.body.token;
}

function photoForm(name) {
  const form = new FormData();
  form.append('photos', new Blob([Buffer.from('fake-image-bytes')], { type: 'image/jpeg' }), name);
  return form;
}

async function report(description, extra = {}) {
  const r = await call('POST', '/orders', { token: tokens.student1, json: { description, locationId: 1, ...extra } });
  assert.equal(r.status, 201, JSON.stringify(r.body));
  return r.body.order;
}

describe('智慧校园报修后端', () => {
  before(async () => {
    db = createDatabase(':memory:', { seed: true });
    server = createApp(db).listen(0);
    await new Promise((resolve) => server.once('listening', resolve));
    base = `http://127.0.0.1:${server.address().port}`;
    for (const u of ['student1', 'teacher1', 'worker1', 'worker2', 'admin']) tokens[u] = await login(u);
  });

  after(() => {
    server.closeAllConnections();
    server.close();
    db.close();
    fs.rmSync(process.env.UPLOAD_DIR, { recursive: true, force: true });
  });

  describe('认证与权限', () => {
    it('密码错误返回 401', async () => {
      const r = await call('POST', '/auth/login', { json: { username: 'student1', password: 'wrong' } });
      assert.equal(r.status, 401);
    });

    it('没有令牌访问业务接口返回 401', async () => {
      assert.equal((await call('GET', '/orders')).status, 401);
    });

    it('角色之间不能越权', async () => {
      assert.equal((await call('GET', '/admin/stats/overview', { token: tokens.student1 })).status, 403);
      assert.equal((await call('GET', '/admin/stats/overview', { token: tokens.worker1 })).status, 403);
      assert.equal((await call('GET', '/worker/pool', { token: tokens.student1 })).status, 403);
      assert.equal((await call('GET', '/orders', { token: tokens.worker1 })).status, 403);
    });

    it('自助注册即使传了 role 也只能得到报修人角色', async () => {
      const r = await call('POST', '/auth/register', {
        json: { username: 'newbie', password: 'abcdef', name: '新人', role: 'admin' },
      });
      assert.equal(r.status, 201);
      assert.equal(r.body.user.role, 'reporter');
      const dup = await call('POST', '/auth/register', { json: { username: 'newbie', password: 'abcdef', name: '新人' } });
      assert.equal(dup.status, 409);
    });
  });

  describe('数据管理控制台', () => {
    it('静态页面可访问，数据接口要求管理员权限', async () => {
      assert.equal((await call('GET', '/admin-console/')).status, 200);
      assert.equal((await call('GET', '/admin/data/catalog')).status, 401);
      assert.equal((await call('GET', '/admin/data/catalog', { token: tokens.student1 })).status, 403);
      const catalog = await call('GET', '/admin/data/catalog', { token: tokens.admin });
      assert.equal(catalog.status, 200);
      assert.equal(catalog.body.tables.length, 11);
    });

    it('搜索分页、导出和字段白名单生效', async () => {
      const found = await call('GET', '/admin/data/users?q=student1&limit=1&offset=0', { token: tokens.admin });
      assert.equal(found.status, 200);
      assert.equal(found.body.rows.length, 1);
      assert.equal(found.body.rows[0].username, 'student1');
      assert.equal(Object.hasOwn(found.body.rows[0], 'password_hash'), false);
      const id = found.body.rows[0].id;
      const denied = await call('PATCH', `/admin/data/users/${id}`, { token: tokens.admin, json: { password_hash: 'x' } });
      assert.equal(denied.status, 400);
      const updated = await call('PATCH', `/admin/data/users/${id}`, { token: tokens.admin, json: { phone: '00123' } });
      assert.equal(updated.status, 200);
      assert.equal(updated.body.row.phone, '00123');
      const exported = await call('GET', '/admin/data/export/users', { token: tokens.admin });
      assert.equal(exported.status, 200);
      assert.equal(Object.hasOwn(exported.body.rows[0], 'password_hash'), false);
      assert.equal((await call('GET', '/admin/data/__proto__', { token: tokens.admin })).status, 404);
    });

    it('新增用户、调整角色、重置密码和删除均记录审计', async () => {
      const created = await call('POST', '/admin/data/users', { token: tokens.admin, json: { username: 'managed1', name: '管理测试', role: 'worker', password: 'initial123' } });
      assert.equal(created.status, 201, JSON.stringify(created.body));
      const id = created.body.row.id;
      assert.equal(Object.hasOwn(created.body.row, 'password_hash'), false);
      const oldSession = await call('POST', '/auth/login', { json: { username: 'managed1', password: 'initial123' } });
      const changed = await call('PATCH', `/admin/data/users/${id}`, { token: tokens.admin, json: { role: 'reporter', password: 'changed123' } });
      assert.equal(changed.status, 200, JSON.stringify(changed.body));
      assert.equal(changed.body.row.role, 'reporter');
      assert.equal((await call('POST', '/auth/login', { json: { username: 'managed1', password: 'changed123' } })).status, 200);
      assert.equal((await call('POST', '/auth/login', { json: { username: 'managed1', password: 'initial123' } })).status, 401);
      assert.equal((await call('GET', '/auth/me', { token: oldSession.body.token })).status, 401);
      assert.equal((await call('DELETE', `/admin/data/users/${id}`, { token: tokens.student1 })).status, 403);
      assert.equal((await call('DELETE', `/admin/data/users/${id}`, { token: tokens.admin })).status, 200);
      const audit = await call('GET', '/admin/data/admin_audit?limit=20', { token: tokens.admin });
      assert.equal(audit.body.rows.filter((row) => row.target_table === 'users' && row.target_id === id).length, 3);
      assert.equal(JSON.stringify(audit.body).includes('changed123'), false);
      assert.equal((await call('DELETE', '/admin/data/admin_audit/1', { token: tokens.admin })).status, 403);
    });

    it('保留最后管理员并拒绝违反关联约束的数据删除', async () => {
      const admin = db.prepare("SELECT id FROM users WHERE username = 'admin'").get();
      assert.equal((await call('PATCH', `/admin/data/users/${admin.id}`, { token: tokens.admin, json: { role: 'worker' } })).status, 409);
      assert.equal((await call('DELETE', `/admin/data/users/${admin.id}`, { token: tokens.admin })).status, 409);
      const invalid = await call('POST', '/admin/data/notifications', { token: tokens.admin, json: { user_id: 999999, type: 'test', title: 'test' } });
      assert.equal(invalid.status, 409);
    });
  });

  describe('报修 → 派单 → 维修 → 评价', () => {
    let orderId;

    it('报修人提交工单，系统给出初步分类', async () => {
      const order = await report('宿舍水龙头漏水，地上都是水');
      orderId = order.id;
      assert.match(order.order_no, /^R\d{12}$/);
      assert.equal(order.status, 'open');
      assert.equal(order.category, '水电');
      assert.equal(order.ai_category, '水电');
      assert.equal(order.location, '1号宿舍楼 101');
    });

    it('其他报修人看不到这张工单', async () => {
      assert.equal((await call('GET', `/orders/${orderId}`, { token: tokens.teacher1 })).status, 404);
    });

    it('管理员智能派单：水电问题派给有水电专长的王师傅', async () => {
      const r = await call('POST', `/admin/orders/${orderId}/assign`, { token: tokens.admin, json: {} });
      assert.equal(r.status, 200);
      assert.equal(r.body.mode, 'auto');
      assert.equal(r.body.assignedTo.name, '王师傅');
      assert.equal(r.body.order.status, 'assigned');
    });

    it('不属于自己的工单，其他维修人员看不到也不能操作', async () => {
      assert.equal((await call('GET', `/orders/${orderId}`, { token: tokens.worker2 })).status, 404);
      assert.equal((await call('POST', `/worker/orders/${orderId}/checkin`, { token: tokens.worker2, json: {} })).status, 404);
    });

    it('未签到不能上传照片、登记耗材或完工', async () => {
      const photo = await call('POST', `/worker/orders/${orderId}/photos`, { token: tokens.worker1, form: photoForm('fix.jpg') });
      assert.equal(photo.status, 409);
      const done = await call('POST', `/worker/orders/${orderId}/complete`, { token: tokens.worker1, json: {} });
      assert.equal(done.status, 409);
    });

    it('现场签到后进入处理中，重复签到被拒绝', async () => {
      const r = await call('POST', `/worker/orders/${orderId}/checkin`, { token: tokens.worker1, json: { lat: 30.5, lng: 114.3 } });
      assert.equal(r.status, 200);
      assert.equal(r.body.order.status, 'processing');
      const again = await call('POST', `/worker/orders/${orderId}/checkin`, { token: tokens.worker1, json: {} });
      assert.equal(again.status, 409);
    });

    it('没有维修结果照片不能完工；上传照片、登记耗材后可以完工', async () => {
      const early = await call('POST', `/worker/orders/${orderId}/complete`, { token: tokens.worker1, json: {} });
      assert.equal(early.status, 409);

      const photo = await call('POST', `/worker/orders/${orderId}/photos`, { token: tokens.worker1, form: photoForm('fix.jpg') });
      assert.equal(photo.status, 200);
      assert.equal(photo.body.order.photos.filter((p) => p.kind === 'repair').length, 1);

      const badQty = await call('POST', `/worker/orders/${orderId}/materials`, { token: tokens.worker1, json: { items: [{ materialId: 1, quantity: 0 }] } });
      assert.equal(badQty.status, 400);
      const mat = await call('POST', `/worker/orders/${orderId}/materials`, { token: tokens.worker1, json: { items: [{ materialId: 1, quantity: 2 }] } });
      assert.equal(mat.status, 200);
      assert.equal(mat.body.order.materials[0].quantity, 2);

      const done = await call('POST', `/worker/orders/${orderId}/complete`, { token: tokens.worker1, json: { note: '更换水龙头' } });
      assert.equal(done.status, 200);
      assert.equal(done.body.order.status, 'done');
    });

    it('报修人评价：评分越界被拒绝，评价一次后不能重复评价', async () => {
      const bad = await call('POST', `/orders/${orderId}/review`, { token: tokens.student1, json: { rating: 9 } });
      assert.equal(bad.status, 400);
      const other = await call('POST', `/orders/${orderId}/review`, { token: tokens.teacher1, json: { rating: 5 } });
      assert.equal(other.status, 404);
      const ok = await call('POST', `/orders/${orderId}/review`, { token: tokens.student1, json: { rating: 5, comment: '很及时' } });
      assert.equal(ok.status, 200);
      assert.equal(ok.body.order.status, 'reviewed');
      assert.equal(ok.body.order.review.rating, 5);
      const again = await call('POST', `/orders/${orderId}/review`, { token: tokens.student1, json: { rating: 4 } });
      assert.equal(again.status, 409);
    });

    it('时间线记录了全过程，报修人收到了进度通知', async () => {
      const r = await call('GET', `/orders/${orderId}`, { token: tokens.student1 });
      const actions = r.body.order.logs.map((l) => l.action);
      for (const a of ['提交报修', '智能派单', '现场签到', '上传维修结果照片', '登记维保耗材', '维修完成', '服务评价']) {
        assert.ok(actions.includes(a), `缺少时间线节点：${a}`);
      }
      const n = await call('GET', '/notifications', { token: tokens.student1 });
      assert.ok(n.body.unread > 0);
      await call('POST', '/notifications/read', { token: tokens.student1, json: {} });
      assert.equal((await call('GET', '/notifications', { token: tokens.student1 })).body.unread, 0);
    });

    it('门窗问题智能派给有门窗专长的赵师傅', async () => {
      const order = await report('宿舍门锁坏了，钥匙拧不动');
      assert.equal(order.category, '门窗');
      const r = await call('POST', `/admin/orders/${order.id}/assign`, { token: tokens.admin, json: {} });
      assert.equal(r.body.assignedTo.name, '赵师傅');
    });
  });

  describe('抢单池', () => {
    it('新工单自动进入抢单池，两人同时抢单只有一人成功', async () => {
      const order = await report('图书馆插座没电了', { priority: 'urgent' });
      assert.equal(order.status, 'open');

      const pool = await call('GET', '/worker/pool', { token: tokens.worker1 });
      assert.ok(pool.body.orders.some((o) => o.id === order.id));

      const results = await Promise.all([
        call('POST', `/worker/orders/${order.id}/grab`, { token: tokens.worker1, json: {} }),
        call('POST', `/worker/orders/${order.id}/grab`, { token: tokens.worker2, json: {} }),
      ]);
      const statuses = results.map((r) => r.status).sort();
      assert.deepEqual(statuses, [200, 409]);

      const winner = results.find((r) => r.status === 200).body.order;
      assert.equal(winner.status, 'assigned');
      const row = db.prepare('SELECT worker_id, status FROM orders WHERE id = ?').get(order.id);
      assert.equal(row.worker_id, winner.worker_id);
      assert.equal(row.status, 'assigned');

      const after = await call('GET', '/worker/pool', { token: tokens.worker1 });
      assert.ok(!after.body.orders.some((o) => o.id === order.id));
    });
  });

  describe('超时预警与督办', () => {
    it('临近时限发预警且不重复，超过时限标记超时并通知', async () => {
      const order = await report('教学楼A空调不制冷');
      const row = db.prepare('SELECT * FROM orders WHERE id = ?').get(order.id);
      const countFor = (userId, type) =>
        db.prepare('SELECT COUNT(*) AS c FROM notifications WHERE user_id = ? AND order_id = ? AND type = ?').get(userId, order.id, type).c;
      const adminId = db.prepare(`SELECT id FROM users WHERE username = 'admin'`).get().id;

      const warnAt = Math.ceil(row.created_at + (row.due_at - row.created_at) * 0.8);
      sla.scan(db, warnAt - 1000);
      assert.equal(db.prepare('SELECT warned FROM orders WHERE id = ?').get(order.id).warned, 0);

      sla.scan(db, warnAt);
      sla.scan(db, warnAt + 1000);
      const warned = db.prepare('SELECT warned, overdue FROM orders WHERE id = ?').get(order.id);
      assert.equal(warned.warned, 1);
      assert.equal(warned.overdue, 0);
      assert.equal(countFor(adminId, 'warning'), 1);

      sla.scan(db, row.due_at + 1);
      assert.equal(db.prepare('SELECT overdue FROM orders WHERE id = ?').get(order.id).overdue, 1);
      assert.equal(countFor(adminId, 'overdue'), 1);
      assert.equal(countFor(row.reporter_id, 'overdue'), 1);
      sla.scan(db, row.due_at + 2000);
      assert.equal(countFor(adminId, 'overdue'), 1);

      const overdueList = await call('GET', '/admin/orders?overdue=1', { token: tokens.admin });
      assert.ok(overdueList.body.orders.some((o) => o.id === order.id));
    });

    it('工单进入广场后可督办，督办会提醒匹配维修人员', async () => {
      const order = await report('教学楼B走廊灯不亮');
      assert.equal(order.status, 'open');

      const assigned = await call('POST', `/admin/orders/${order.id}/assign`, { token: tokens.admin, json: {} });
      const workerId = assigned.body.order.worker_id;
      const urged = await call('POST', `/admin/orders/${order.id}/urge`, { token: tokens.admin, json: { note: '今天内处理' } });
      assert.equal(urged.status, 200);
      assert.equal(urged.body.order.urge_count, 1);
      const c = db.prepare(`SELECT COUNT(*) AS c FROM notifications WHERE user_id = ? AND order_id = ? AND type = 'urge'`).get(workerId, order.id).c;
      assert.equal(c, 1);
    });
  });

  describe('统计', () => {
    it('总览、损坏频次和维修人员绩效', async () => {
      const overview = await call('GET', '/admin/stats/overview', { token: tokens.admin });
      assert.equal(overview.status, 200);
      assert.ok(overview.body.total >= 5);
      assert.ok(overview.body.overdueTotal >= 1);

      for (const by of ['building', 'category', 'month']) {
        const r = await call('GET', `/admin/stats/damage?by=${by}`, { token: tokens.admin });
        assert.equal(r.status, 200);
        assert.ok(r.body.items.length > 0, `${by} 没有数据`);
      }
      const month = await call('GET', '/admin/stats/damage?by=month', { token: tokens.admin });
      assert.match(month.body.items[0].label, /^\d{4}-\d{2}$/);

      assert.equal((await call('GET', '/admin/stats/damage?by=constructor', { token: tokens.admin })).status, 400);
      assert.equal((await call('GET', '/admin/stats/damage?by=id;drop', { token: tokens.admin })).status, 400);

      const workers = await call('GET', '/admin/stats/workers', { token: tokens.admin });
      const wang = workers.body.workers.find((w) => w.name === '王师傅');
      assert.ok(wang.done_count >= 1);
      assert.ok(wang.checkin_count >= 1);
      assert.equal(wang.avg_rating, 5);
    });
  });

  describe('故障分类器（本地规则回退）', () => {
    it('根据文字描述分类，并如实声明没有分析图片', () => {
      const a = classify({ text: '水龙头漏水' });
      assert.equal(a.category, '水电');
      assert.equal(a.imageAnalyzed, false);
      assert.equal(classify({ text: '宿舍灯不亮' }).category, '照明');
      assert.equal(classify({ text: 'wifi 信号很差' }).category, '网络');
    });

    it('没有匹配时归为其他，文件名只作为弱提示', () => {
      const other = classify({ text: '今天心情不错' });
      assert.equal(other.category, '其他');
      assert.equal(other.confidence, 0.2);
      assert.equal(classify({ text: '', fileNames: ['/tmp/water_leak.jpg'] }).category, '水电');
    });
  });
});
