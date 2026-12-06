const state = { token: sessionStorage.getItem('adminToken'), catalog: [], table: 'orders', q: '', offset: 0, limit: 50, meta: null, rows: [], editingId: null };
const $ = (selector) => document.querySelector(selector);
const labels = { id:'编号',username:'账号',name:'姓名',role:'角色',phone:'电话',skill:'专长',created_at:'创建时间',building:'楼栋',room:'房间',unit:'单位',order_no:'工单号',reporter_id:'报修人',worker_id:'维修人',location_id:'位置',location_text:'位置文本',category:'类别',description:'描述',priority:'优先级',status:'状态',ai_category:'AI类别',ai_confidence:'置信度',ai_summary:'AI摘要',overdue:'超时',warned:'已预警',urge_count:'督办次数',assigned_at:'派单时间',started_at:'签到时间',done_at:'完工时间',due_at:'截止时间',order_id:'工单编号',actor_id:'操作人',actor_name:'操作账号',target_table:'目标表',target_id:'目标编号',fields:'修改字段',action:'动作',note:'备注',kind:'类型',path:'文件路径',material_id:'耗材',quantity:'数量',lat:'纬度',lng:'经度',rating:'评分',comment:'评价',user_id:'用户',type:'类型',title:'标题',body:'内容',is_read:'已读',password:'密码' };
const choices = { role:{reporter:'报修人',worker:'维修人员',admin:'管理员'}, status:{pending:'待派单',open:'工单广场',assigned:'已派单',processing:'处理中',done:'已完成',reviewed:'已评价'}, priority:{normal:'普通',urgent:'紧急'}, kind:{report:'报修照片',repair:'维修照片'}, overdue:{0:'否',1:'是'}, warned:{0:'否',1:'是'}, is_read:{0:'否',1:'是'} };

function escapeHtml(value) { return String(value ?? '').replace(/[&<>'"]/g, (c) => ({'&':'&amp;','<':'&lt;','>':'&gt;',"'":'&#39;','"':'&quot;'}[c])); }
function formatValue(key, value) {
  if (value === null || value === undefined) return '—';
  if (key.endsWith('_at')) { const date = new Date(Number(value)); return Number.isNaN(date.getTime()) ? value : date.toLocaleString('zh-CN'); }
  if (choices[key]) return choices[key][value] || value;
  if (key === 'ai_confidence') return `${Math.round(Number(value) * 100)}%`;
  return value;
}
async function api(path, options = {}) {
  const res = await fetch(path, { ...options, headers: { 'Content-Type':'application/json', ...(options.headers || {}), Authorization:`Bearer ${state.token}` } });
  const data = await res.json().catch(() => ({}));
  if (res.status === 401) { logout(); throw new Error('登录已过期'); }
  if (!res.ok) throw new Error(data.error || '请求失败');
  return data;
}
function show(view) { $('#loginView').classList.toggle('hidden', view !== 'login'); $('#appView').classList.toggle('hidden', view !== 'app'); }
function logout() { sessionStorage.removeItem('adminToken'); state.token = null; show('login'); }
function renderOverview(catalog) {
  const total = catalog.reduce((sum, item) => sum + item.count, 0);
  const order = catalog.find((item) => item.key === 'orders');
  $('#overview').innerHTML = [['数据表',catalog.length,'个业务及审计表'],['记录总量',total,'条记录'],['工单记录',order?.count || 0,'条工单数据'],['当前权限','管理员','数据管理']].map(([label,value,hint]) => `<div class="stat"><div class="label">${label}</div><div class="value">${escapeHtml(value)}</div><div class="hint">${hint}</div></div>`).join('');
}
function renderNav() {
  $('#tableNav').innerHTML = state.catalog.map((item) => `<button class="nav-item ${item.key === state.table ? 'active' : ''}" data-table="${item.key}"><span>${item.label}</span><span class="count">${item.count}</span></button>`).join('');
  document.querySelectorAll('.nav-item').forEach((button) => button.addEventListener('click', () => { state.table = button.dataset.table; state.offset = 0; state.q = ''; $('#searchInput').value = ''; renderNav(); loadRows(); }));
}
async function loadCatalog() { const data = await api('/admin/data/catalog'); state.catalog = data.tables; renderOverview(state.catalog); renderNav(); }
async function loadRows() {
  try {
    const data = await api(`/admin/data/${state.table}?limit=${state.limit}&offset=${state.offset}&q=${encodeURIComponent(state.q)}`);
    state.meta = data; state.rows = data.rows;
    $('#pageTitle').textContent = data.label; $('#tableLabel').textContent = data.label;
    $('#tableMeta').textContent = `共 ${data.total} 条记录 · 当前显示 ${data.rows.length} 条 · ${data.readonly ? '只读' : '可新增、编辑和删除'}`;
    $('#createBtn').disabled = data.readonly;
    $('#tableHead').innerHTML = `<tr>${data.columns.map((c) => `<th>${escapeHtml(labels[c] || c)}</th>`).join('')}<th>操作</th></tr>`;
    $('#tableBody').innerHTML = data.rows.length ? data.rows.map((row, index) => `<tr>${data.columns.map((c) => `<td title="${escapeHtml(formatValue(c,row[c]))}">${escapeHtml(formatValue(c,row[c]))}</td>`).join('')}<td>${data.readonly ? '只读' : `<button class="row-action edit-row" data-row="${index}">编辑</button> <button class="row-action delete-row" data-row="${index}">删除</button>`}</td></tr>`).join('') : `<tr><td colspan="${data.columns.length + 1}" class="empty">没有匹配记录</td></tr>`;
    document.querySelectorAll('.edit-row').forEach((button) => button.addEventListener('click', () => openEditor(state.rows[Number(button.dataset.row)])));
    document.querySelectorAll('.delete-row').forEach((button) => button.addEventListener('click', () => deleteRow(state.rows[Number(button.dataset.row)])));
    const pages = Math.max(1, Math.ceil(data.total / data.limit));
    $('#pageInfo').textContent = `第 ${Math.floor(data.offset / data.limit) + 1} / ${pages} 页`;
    $('#prevBtn').disabled = data.offset === 0; $('#nextBtn').disabled = data.offset + data.limit >= data.total;
  } catch (error) { $('#tableBody').innerHTML = `<tr><td colspan="30" class="empty">${escapeHtml(error.message)}</td></tr>`; }
}
function openEditor(row = null) {
  state.editingId = row?.id ?? null;
  $('#dialogTitle').textContent = row ? `编辑 ${state.meta.label} #${row.id}` : `新增 ${state.meta.label}`;
  $('#editError').textContent = '';
  $('#editFields').innerHTML = state.meta.fields.map((field) => {
    const value = row ? row[field.name] ?? '' : '';
    const required = !row && field.required && field.defaultValue === null && field.name !== 'created_at';
    const label = `${labels[field.name] || field.name}${field.name.endsWith('_at') ? '（毫秒时间戳）' : ''}`;
    let input;
    if (choices[field.name]) {
      const options = Object.entries(choices[field.name]).map(([key, text]) => `<option value="${key}" ${String(value) === key ? 'selected' : ''}>${text}</option>`).join('');
      input = `<select name="${field.name}" ${required ? 'required' : ''}><option value="">请选择</option>${options}</select>`;
    } else if (['description','ai_summary','note','comment','body'].includes(field.name)) {
      input = `<textarea name="${field.name}" ${required ? 'required' : ''}>${escapeHtml(value)}</textarea>`;
    } else {
      input = `<input name="${field.name}" value="${escapeHtml(value)}" ${required ? 'required' : ''}>`;
    }
    return `<label>${escapeHtml(label)}${input}</label>`;
  }).join('') + (state.table === 'users' ? `<label>${row ? '重置密码（留空不修改）' : '初始密码（至少 6 位）'}<input name="password" type="password" minlength="6" autocomplete="new-password" ${row ? '' : 'required'}></label>` : '');
  $('#editDialog').showModal();
}
async function saveEditor(event) {
  event.preventDefault();
  const payload = Object.fromEntries(new FormData($('#editForm')).entries());
  if (!payload.password) delete payload.password;
  if (state.editingId === null) {
    for (const field of state.meta.fields) {
      if (payload[field.name] === '' && (field.defaultValue !== null || field.name === 'created_at' || !field.required)) delete payload[field.name];
    }
  }
  const creating = state.editingId === null;
  try {
    await api(`/admin/data/${state.table}${creating ? '' : `/${state.editingId}`}`, { method:creating ? 'POST' : 'PATCH', body:JSON.stringify(payload) });
    $('#editDialog').close(); await loadCatalog(); await loadRows();
  } catch (error) { $('#editError').textContent = error.message; }
}
async function deleteRow(row) {
  if (!confirm(`确定删除 ${state.meta.label} #${row.id}？此操作不可撤销。`)) return;
  try { await api(`/admin/data/${state.table}/${row.id}`, { method:'DELETE' }); await loadCatalog(); await loadRows(); }
  catch (error) { alert(error.message); }
}
function exportData() {
  api(`/admin/data/export/${state.table}`).then((data) => {
    const url = URL.createObjectURL(new Blob([JSON.stringify(data,null,2)], { type:'application/json' }));
    const link = document.createElement('a'); link.href = url; link.download = `${state.table}-export.json`; link.click(); URL.revokeObjectURL(url);
  }).catch((error) => alert(error.message));
}
$('#loginForm').addEventListener('submit', async (event) => {
  event.preventDefault(); $('#loginError').textContent = '';
  try {
    const res = await fetch('/auth/login', { method:'POST', headers:{'Content-Type':'application/json'}, body:JSON.stringify(Object.fromEntries(new FormData(event.target).entries())) });
    const data = await res.json();
    if (!res.ok || data.user.role !== 'admin') throw new Error('账号、密码错误或不是管理员');
    state.token = data.token; sessionStorage.setItem('adminToken', state.token); $('#sessionName').textContent = data.user.name;
    show('app'); await loadCatalog(); await loadRows();
  } catch (error) { $('#loginError').textContent = error.message; }
});
$('#logoutBtn').addEventListener('click', logout);
$('#refreshBtn').addEventListener('click', () => { loadCatalog(); loadRows(); });
$('#searchBtn').addEventListener('click', () => { state.q = $('#searchInput').value.trim(); state.offset = 0; loadRows(); });
$('#searchInput').addEventListener('keydown', (event) => { if (event.key === 'Enter') $('#searchBtn').click(); });
$('#exportBtn').addEventListener('click', exportData);
$('#createBtn').addEventListener('click', () => openEditor());
$('#prevBtn').addEventListener('click', () => { state.offset = Math.max(0, state.offset - state.limit); loadRows(); });
$('#nextBtn').addEventListener('click', () => { state.offset += state.limit; loadRows(); });
$('#editForm').addEventListener('submit', saveEditor);
document.querySelectorAll('.close-dialog').forEach((button) => button.addEventListener('click', () => $('#editDialog').close()));
if (state.token) { show('app'); loadCatalog().then(loadRows).catch(logout); } else show('login');
