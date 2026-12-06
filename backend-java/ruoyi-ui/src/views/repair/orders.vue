<template>
 <main class="repair-page"><div class="repair-heading"><div><span class="repair-eyebrow">WORK ORDERS</span><h1>工单广场</h1><p>报修提交后自动进入广场。按进度查看、指派和督办每一张工单。</p></div><el-button icon="Refresh" @click="load">刷新</el-button></div>
 <section class="repair-card"><div class="repair-toolbar"><el-select v-model="filters.status" clearable placeholder="全部状态" style="width:155px"><el-option v-for="(v,k) in statusNames" :key="k" :label="v" :value="k"/></el-select><el-select v-model="filters.priority" clearable placeholder="全部优先级" style="width:160px"><el-option label="紧急" value="urgent"/><el-option label="普通" value="normal"/></el-select><el-checkbox v-model="late">仅看超时</el-checkbox><el-input v-model="keyword" clearable prefix-icon="Search" placeholder="搜索工单、故障描述、位置" style="width:300px;margin-left:auto"/></div>
 <el-table :data="rows" v-loading="loading"><el-table-column label="工单 / 描述" min-width="250"><template #default="{row}"><el-button link type="primary" @click="show(row.id)">{{ row.order_no }}</el-button><div style="margin-top:5px;color:#78869a;font-size:12px">{{ row.description }}</div></template></el-table-column><el-table-column prop="category" label="类别" width="80"/><el-table-column prop="location" label="位置" min-width="160"/><el-table-column label="状态" width="125"><template #default="{row}"><el-tag :type="statusTypes[row.status]">{{ statusNames[row.status] }}</el-tag><el-tag v-if="row.overdue" type="danger" size="small" style="margin-top:4px">超时</el-tag></template></el-table-column><el-table-column label="优先级" width="85"><template #default="{row}"><span :style="{color:row.priority==='urgent'?'#d85b51':'#7b899b'}">{{row.priority==='urgent'?'● 紧急':'普通'}}</span></template></el-table-column><el-table-column prop="reporter_name" label="报修人" width="100"/><el-table-column prop="worker_name" label="维修人员" width="105"/><el-table-column label="操作" fixed="right" width="235"><template #default="{row}"><el-button link type="primary" @click="show(row.id)">详情</el-button><el-button v-if="['pending','open'].includes(row.status) || canReassign(row)" link type="primary" @click="assign(row)">{{ canReassign(row) ? '转派' : '指派' }}</el-button><el-button v-if="['open','assigned','processing'].includes(row.status)" link type="warning" @click="urge(row)">督办</el-button><el-button v-if="row.status==='pending'" link @click="publish(row)">进入广场</el-button></template></el-table-column></el-table>
 <el-pagination v-model:current-page="page" :page-size="pageSize" :total="total" layout="total, prev, pager, next"/></section>
 <el-drawer v-model="drawer" title="工单详情" size="min(700px, 100vw)"><div v-if="detail"><el-descriptions :column="2" border><el-descriptions-item label="工单号" :span="2">{{detail.order_no}}</el-descriptions-item><el-descriptions-item label="状态">{{statusNames[detail.status]}}</el-descriptions-item><el-descriptions-item label="类别">{{detail.category}}</el-descriptions-item><el-descriptions-item label="位置" :span="2">{{detail.location}}</el-descriptions-item><el-descriptions-item label="故障描述" :span="2">{{detail.description}}</el-descriptions-item><el-descriptions-item label="AI 初步判断" :span="2">{{detail.ai_summary||'暂无照片分析摘要'}}</el-descriptions-item><el-descriptions-item label="报修人">{{detail.reporter_name}} {{detail.reporter_phone}}</el-descriptions-item><el-descriptions-item label="维修人员">{{detail.worker_name||'待接单'}}</el-descriptions-item><el-descriptions-item label="提交时间">{{formatTime(detail.created_at)}}</el-descriptions-item><el-descriptions-item label="截止时间">{{formatTime(detail.due_at)}}</el-descriptions-item></el-descriptions>
 <h3 style="margin-top:26px">现场与维修照片</h3><el-empty v-if="!detail.photos?.length" description="暂无照片" :image-size="70"/><div style="display:flex;gap:12px;flex-wrap:wrap"><div v-for="photo in photos" :key="photo.id"><el-image v-if="photo.src" :src="photo.src" :preview-src-list="photoPreview" :initial-index="photoPreview.indexOf(photo.src)" preview-teleported fit="cover" class="repair-photo"/><div v-else class="repair-photo repair-photo-placeholder">{{ photo.failed ? '照片加载失败' : '正在加载' }}</div><div style="color:#7b899b;font-size:12px;margin-top:5px">{{photo.kind==='report'?'报修现场':'维修结果'}}</div></div></div>
 <h3 style="margin-top:26px">耗材登记</h3><el-table :data="detail.materials"><el-table-column prop="name" label="耗材"/><el-table-column prop="quantity" label="数量"/><el-table-column prop="unit" label="单位"/></el-table>
 <h3 style="margin-top:26px">流转记录</h3><el-timeline><el-timeline-item v-for="log in detail.logs" :key="log.id" :timestamp="formatTime(log.created_at)" color="#22a399"><b>{{log.action}}</b><div style="color:#7b899b;margin-top:5px">{{log.actor_name||'系统'}} · {{log.note||'—'}}</div></el-timeline-item></el-timeline><el-alert v-if="detail.review" :title="`服务评价：${detail.review.rating} 星`" :description="detail.review.comment" type="success" :closable="false"/></div><el-skeleton v-else-if="detailLoading" :rows="6" animated/><el-empty v-else description="无法加载工单详情"/></el-drawer>
 <el-dialog v-model="assignDialog" :title="reassigning ? '转派维修人员' : '指派维修人员'" width="440px"><p v-if="reassigning" style="color:#7b899b">转派后由新维修人员重新签到，原截止时间和维修记录保留。</p><p v-else style="color:#7b899b">留空则按维修专长与当前工单负载自动分配。</p><el-select v-model="workerId" clearable :placeholder="reassigning ? '请选择新维修人员' : '智能选择维修人员'" style="width:100%"><el-option v-for="w in workers" :key="w.id" :value="w.id" :label="`${w.name} · ${w.skill||'通用'} · 在办 ${w.active_count} 单`"/></el-select><template #footer><el-button @click="assignDialog=false">取消</el-button><el-button type="primary" :loading="saving" :disabled="reassigning && !workerId" @click="doAssign">{{ reassigning ? '确认转派' : '确认指派' }}</el-button></template></el-dialog>
 </main>
</template>
<script setup>
import { computed, onBeforeUnmount, onMounted, reactive, ref, watch } from 'vue'
import { ElMessage, ElMessageBox } from 'element-plus'
import { getAvailableWorkers, getOrder, getOrderPhoto, getOrders, orderAction } from '@/api/repair'
import { statusNames, statusTypes, formatTime } from './shared'
import './repair.scss'

const pageSize = 15
const rows = ref([])
const total = ref(0)
const loading = ref(false)
const keyword = ref('')
const page = ref(1)
const late = ref(false)
const filters = reactive({ status: '', priority: '' })
const drawer = ref(false)
const detail = ref(null)
const detailLoading = ref(false)
const photos = ref([])
const photoPreview = computed(() => photos.value.map(photo => photo.src).filter(Boolean))
const workers = ref([])
const assignDialog = ref(false)
const workerId = ref(null)
const selected = ref(null)
const saving = ref(false)
let listRequest = 0
let detailRequest = 0
let assignRequest = 0
let filterTimer

function canReassign(order) {
  return !!order?.worker_id && ['assigned', 'processing'].includes(order.status)
}
const reassigning = computed(() => canReassign(selected.value))

async function load() {
  clearTimeout(filterTimer)
  const request = ++listRequest
  loading.value = true
  try {
    const result = await getOrders({
      ...filters, overdue: late.value ? '1' : '', q: keyword.value.trim(),
      limit: pageSize, offset: (page.value - 1) * pageSize
    })
    if (request !== listRequest) return
    rows.value = result.orders
    total.value = result.total
  } catch {
    if (request === listRequest) rows.value = []
  } finally {
    if (request === listRequest) loading.value = false
  }
}
function resetPage() {
  if (page.value === 1) void load()
  else page.value = 1
}
watch(page, load)
watch([() => filters.status, () => filters.priority, late], resetPage)
watch(keyword, () => {
  listRequest++
  loading.value = true
  clearTimeout(filterTimer)
  filterTimer = setTimeout(resetPage, 250)
})

function releasePhotos() {
  photos.value.forEach(photo => { if (photo.src) URL.revokeObjectURL(photo.src) })
  photos.value = []
}
async function loadPhoto(photo, request) {
  try {
    const blob = await getOrderPhoto(photo.url)
    if (request === detailRequest && drawer.value) photo.src = URL.createObjectURL(blob)
  } catch {
    if (request === detailRequest && drawer.value) photo.failed = true
  }
}
async function show(id) {
  const request = ++detailRequest
  releasePhotos()
  detail.value = null
  drawer.value = true
  detailLoading.value = true
  try {
    const result = await getOrder(id)
    if (request !== detailRequest || !drawer.value) return
    detail.value = result.order
    photos.value = (detail.value.photos || []).map(photo => ({ ...photo, src: '', failed: false }))
    photos.value.forEach(photo => { void loadPhoto(photo, request) })
  } catch {
    // The request interceptor presents errors to the user.
  } finally {
    if (request === detailRequest) detailLoading.value = false
  }
}
watch(drawer, open => {
  if (!open) { detailRequest++; releasePhotos(); detail.value = null }
})

async function assign(row) {
  const request = ++assignRequest
  try {
    const { workers: available } = await getAvailableWorkers()
    if (request !== assignRequest) return
    selected.value = row
    workerId.value = null
    workers.value = available.filter(worker => worker.id !== row.worker_id)
    assignDialog.value = true
  } catch {
    // The request interceptor presents errors to the user.
  }
}
async function doAssign() {
  if (saving.value) return
  saving.value = true
  const row = selected.value
  const changing = canReassign(row)
  const action = changing ? 'reassign' : 'assign'
  const data = changing ? { workerId: workerId.value, previousWorkerId: row.worker_id }
    : workerId.value ? { workerId: workerId.value } : {}
  try {
    await orderAction(row.id, action, data)
    ElMessage.success(changing ? '转派成功' : '指派成功')
    assignDialog.value = false
    await load()
  } finally {
    saving.value = false
  }
}
async function urge(row) {
  try {
    const { value } = await ElMessageBox.prompt('填写督办备注（可选）', '督办工单', {
      inputPlaceholder: '请尽快处理', inputValidator: value => !value || value.length <= 200 || '备注最多 200 字'
    })
    await orderAction(row.id, 'urge', { note: value || '' })
    ElMessage.success('已发送督办提醒')
    await load()
  } catch (error) {
    if (error !== 'cancel' && error !== 'close') throw error
  }
}
async function publish(row) {
  await orderAction(row.id, 'open')
  ElMessage.success('已进入工单广场')
  await load()
}
onMounted(load)
onBeforeUnmount(() => {
  clearTimeout(filterTimer)
  listRequest++
  detailRequest++
  assignRequest++
  releasePhotos()
})
</script>
<style scoped>
.repair-photo { width: 130px; height: 100px; border-radius: 10px; }
.repair-photo-placeholder { display: grid; place-items: center; background: #f3f5f7; color: #586477; font-size: 12px; }
</style>
