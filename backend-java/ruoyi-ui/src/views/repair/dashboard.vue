<template>
  <main class="repair-page" v-loading="loading">
    <div class="repair-heading"><div><span class="repair-eyebrow">CAMPUS CARE / 校园运维</span><h1>让校园的每一次报修，都有回应</h1><p>工单流转、维修进度与服务质量，在这里一目了然。</p></div><el-button icon="Refresh" @click="load">刷新数据</el-button></div>
    <section class="repair-metrics">
      <div v-for="m in metrics" :key="m.title" class="repair-metric"><span>{{ m.title }}</span><strong>{{ m.value }}</strong><small>{{ m.note }}</small></div>
    </section>
    <div class="repair-grid"><section class="repair-card"><h3>故障分布 <el-radio-group v-model="dimension" size="small" style="float:right" @change="loadDamage"><el-radio-button value="category">类别</el-radio-button><el-radio-button value="building">楼宇</el-radio-button><el-radio-button value="month">月份</el-radio-button></el-radio-group></h3><div ref="chartEl" style="height:290px" /></section>
      <section class="repair-card"><h3>工单处理进度</h3><div v-for="(label,key) in statusNames" :key="key" style="margin:18px 0"><div style="display:flex;justify-content:space-between;margin-bottom:7px;font-size:13px"><span>{{ label }}</span><b>{{ overview.byStatus?.[key] || 0 }}</b></div><el-progress :percentage="overview.total ? Math.round((overview.byStatus?.[key] || 0) / overview.total * 100) : 0" :show-text="false" :stroke-width="7" color="#22a399" /></div></section></div>
    <section class="repair-card"><div style="display:flex;justify-content:space-between"><h3>最近工单</h3><el-button link type="primary" @click="$router.push('/repair/orders')">查看全部 →</el-button></div><el-table :data="recent"><el-table-column prop="order_no" label="工单号" min-width="200"/><el-table-column prop="description" label="故障描述" min-width="200" show-overflow-tooltip/><el-table-column prop="location" label="报修位置" min-width="160"/><el-table-column label="状态" width="120"><template #default="{row}"><el-tag :type="statusTypes[row.status]" effect="light">{{ statusNames[row.status] }}</el-tag></template></el-table-column><el-table-column prop="worker_name" label="负责人员" width="110"/></el-table><el-empty v-if="!recent.length" description="还没有报修工单" /></section>
  </main>
</template>
<script setup>
import * as echarts from 'echarts'
import { getOverview, getDamage, getOrders } from '@/api/repair'
import { statusNames, statusTypes } from './shared'
import './repair.scss'
const loading=ref(false),overview=ref({}),recent=ref([]),dimension=ref('category'),chartEl=ref(null)
let chart
const metrics=computed(()=>[{title:'累计报修',value:overview.value.total||0,note:`今日新增 ${overview.value.todayNew||0} 张`},{title:'工单广场',value:overview.value.byStatus?.open||0,note:'新工单自动进入，维修人员自主接单'},{title:'超时待处理',value:overview.value.overdueActive||0,note:'及时督办，缩短等待时间'},{title:'服务评分',value:overview.value.avgRating??'—',note:'来自报修人的真实评价 · 满分 5 分'}])
async function loadDamage(){const d=await getDamage(dimension.value);await nextTick();if(!chart&&chartEl.value)chart=echarts.init(chartEl.value);chart?.setOption({textStyle:{fontFamily:'Microsoft YaHei'},tooltip:{trigger:'axis'},grid:{left:100,right:25,top:20,bottom:25},xAxis:{type:'value',min:0,minInterval:1,splitLine:{lineStyle:{color:'#eef2f6'}}},yAxis:{type:'category',data:d.items.map(x=>x.label),axisTick:{show:false},axisLine:{show:false}},series:[{type:'bar',data:d.items.map(x=>x.total),barMaxWidth:22,itemStyle:{color:'#22a399',borderRadius:[0,5,5,0]},label:{show:true,position:'right'}}]},true)}
async function load(){loading.value=true;try{const [o,r]=await Promise.all([getOverview(),getOrders()]);overview.value=o;recent.value=r.orders.slice(0,6);await loadDamage()}finally{loading.value=false}}
const resize=()=>chart?.resize()
onMounted(()=>{load();window.addEventListener('resize',resize)})
onBeforeUnmount(()=>{window.removeEventListener('resize',resize);chart?.dispose()})
</script>
