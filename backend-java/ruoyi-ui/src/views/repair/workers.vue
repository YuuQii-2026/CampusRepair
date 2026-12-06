<template>
  <main class="repair-page" v-loading="loading">
    <div class="repair-heading"><div><span class="repair-eyebrow">TEAM & SERVICE</span><h1>维修绩效与考勤</h1><p>关注人员负荷、服务质量与现场到达记录。</p></div><el-button icon="Refresh" @click="load">刷新</el-button></div>
    <section class="repair-metrics"><div class="repair-metric"><span>维修人员</span><strong>{{ workers.length }}</strong><small>校园维修服务团队</small></div><div class="repair-metric"><span>累计完工</span><strong>{{ total('done_count') }}</strong><small>已完成与已评价工单</small></div><div class="repair-metric"><span>在办工单</span><strong>{{ total('active_count') }}</strong><small>已接单与维修中</small></div><div class="repair-metric"><span>现场签到</span><strong>{{ total('checkin_count') }}</strong><small>各工单现场考勤记录</small></div></section>
    <section class="repair-card"><h3>团队服务记录</h3><el-table :data="workers" stripe><el-table-column prop="name" label="维修人员" min-width="120"/><el-table-column prop="skill" label="专长" min-width="160"/><el-table-column prop="phone" label="电话" min-width="140"/><el-table-column prop="done_count" label="完工" width="85" sortable/><el-table-column prop="active_count" label="在办" width="85" sortable/><el-table-column label="平均用时" min-width="110"><template #default="{row}">{{row.avg_minutes==null?'—':`${row.avg_minutes} 分钟`}}</template></el-table-column><el-table-column label="平均评分" width="100"><template #default="{row}">{{row.avg_rating??'—'}}</template></el-table-column><el-table-column prop="overdue_count" label="超时" width="80"/><el-table-column prop="checkin_count" label="签到次数" width="100"/><el-table-column prop="checkin_days" label="出勤天数" width="100"/><el-table-column label="最近签到" min-width="190"><template #default="{row}">{{formatTime(row.last_checkin)}}</template></el-table-column></el-table><el-empty v-if="!workers.length" description="暂没有维修人员"/></section>
  </main>
</template>
<script setup>
import { getWorkers } from '@/api/repair'
import { formatTime } from './shared'
import './repair.scss'
const workers=ref([]),loading=ref(false)
const total=key=>workers.value.reduce((n,w)=>n+Number(w[key]||0),0)
async function load(){loading.value=true;try{workers.value=(await getWorkers()).workers}finally{loading.value=false}}
onMounted(load)
</script>
