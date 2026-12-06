<template>
  <main class="repair-page" v-loading="loading">
    <div class="repair-heading"><div><span class="repair-eyebrow">DATA WORKSPACE</span><h1>业务数据管理</h1><p>维护业务原始记录，所有写入都会记入管理操作日志。</p></div><el-button icon="Refresh" @click="reload">刷新</el-button></div>
    <section class="repair-card">
      <div class="repair-toolbar"><el-select v-model="selected" style="width:220px" @change="changeTable"><el-option v-for="t in tables" :key="t.key" :value="t.key" :label="`${t.label} · ${t.count}`" /></el-select><el-input v-model="query" clearable placeholder="搜索当前表" style="width:240px" @keyup.enter="search" @clear="search"/><el-button @click="search" icon="Search">搜索</el-button><el-button type="primary" icon="Plus" :disabled="data.readonly" @click="edit()">新增记录</el-button><el-button icon="Download" @click="download">导出 JSON</el-button></div>
      <el-alert v-if="data.readonly" title="操作日志只读，记录新增、修改、删除及变更字段。" :closable="false" type="info" style="margin:16px 0"/>
      <el-table :data="data.rows || []" stripe border row-key="id" style="margin-top:18px" empty-text="没有匹配的记录">
        <el-table-column v-for="col in data.columns" :key="col" :prop="col" :label="labels[col] || col" :min-width="col==='id'?75:155" show-overflow-tooltip><template #default="{row}"><span>{{ display(col,row[col]) }}</span></template></el-table-column>
        <el-table-column v-if="!data.readonly" label="操作" fixed="right" width="140"><template #default="{row}"><el-button link type="primary" @click="edit(row)">编辑</el-button><el-button link type="danger" @click="remove(row)">删除</el-button></template></el-table-column>
      </el-table>
      <el-pagination v-model:current-page="page" :page-size="20" :total="data.total || 0" layout="total, prev, pager, next" style="margin-top:20px;justify-content:flex-end" @current-change="load"/>
    </section>
    <el-dialog v-model="dialog" :title="`${editingId?'编辑':'新增'}${data.label || ''}`" width="min(680px,94vw)" append-to-body destroy-on-close :close-on-click-modal="false">
      <el-form label-position="top" @submit.prevent="save"><div class="data-fields">
        <el-form-item v-for="field in formFields" :key="field.name" :label="labels[field.name] || field.name" :required="!!field.required">
          <el-select v-if="choices[field.name]" v-model="form[field.name]" :clearable="!field.required" style="width:100%"><el-option v-for="o in choices[field.name]" :key="o.value" :value="o.value" :label="o.label"/></el-select>
          <el-date-picker v-else-if="field.name.endsWith('_at')" v-model="form[field.name]" type="datetime" value-format="x" clearable style="width:100%"/>
          <el-input v-else-if="field.name==='password'" v-model="form.password" show-password type="password" autocomplete="new-password" :placeholder="editingId?'留空保留原密码':'6~20 位密码'"/>
          <el-input v-else v-model="form[field.name]" :type="['description','note','body','comment','ai_summary'].includes(field.name)?'textarea':'text'" :autosize="{minRows:2,maxRows:5}" :placeholder="field.type==='INTEGER'?'整数':field.type==='REAL'?'数值':''"/>
        </el-form-item></div>
      </el-form><template #footer><el-button @click="dialog=false">取消</el-button><el-button type="primary" :loading="saving" @click="save">保存</el-button></template>
    </el-dialog>
  </main>
</template>
<script setup>
import { ElMessage, ElMessageBox } from 'element-plus'
import { getCatalog, getData, saveData, removeData, exportData } from '@/api/repair'
import { labels, statusNames, formatTime } from './shared'
import './repair.scss'
const tables=ref([]), selected=ref('users'), data=ref({}), query=ref(''), page=ref(1), loading=ref(false), dialog=ref(false), saving=ref(false), editingId=ref(null), form=ref({})
const options=a=>a.map(v=>({value:v,label:String(v)}))
const choices={role:[{value:'admin',label:'管理员'},{value:'worker',label:'维修人员'},{value:'reporter',label:'报修人'}],priority:[{value:'normal',label:'普通'},{value:'urgent',label:'紧急'}],status:Object.entries(statusNames).map(([value,label])=>({value,label})),category:options(['水电','门窗','家具','网络','空调','照明','其他']),ai_category:options(['水电','门窗','家具','网络','空调','照明','其他']),kind:[{value:'report',label:'报修照片'},{value:'repair',label:'维修照片'}],overdue:options([0,1]),warned:options([0,1]),is_read:options([0,1])}
const formFields=computed(()=>[...(data.value.fields || []),...(selected.value==='users'?[{name:'password',type:'TEXT',required:!editingId.value}]:[])])
function display(k,v){if(v==null)return '—';if(k.endsWith('_at'))return formatTime(v);if(choices[k])return choices[k].find(x=>String(x.value)===String(v))?.label??v;return v}
async function load(){loading.value=true;try{data.value=await getData(selected.value,{q:query.value,limit:20,offset:(page.value-1)*20})}finally{loading.value=false}}
async function reload(){const c=await getCatalog();tables.value=c.tables;await load()}
function search(){page.value=1;load()}
function changeTable(){query.value='';page.value=1;load()}
function edit(row){editingId.value=row?.id || null;form.value={};for(const f of data.value.fields || []){let v=row?row[f.name]:f.name==='created_at'?Date.now():f.defaultValue??null;if(v!=null && choices[f.name])v=choices[f.name].find(x=>String(x.value)===String(v))?.value??v;form.value[f.name]=v}dialog.value=true}
async function save(){const payload={...form.value};if(selected.value==='users' && !payload.password)delete payload.password;for(const f of formFields.value){if(f.required && (payload[f.name]==null || String(payload[f.name]).trim()==='')){ElMessage.warning(`请填写${labels[f.name] || f.name}`);return}}saving.value=true;try{await saveData(selected.value,editingId.value,payload);dialog.value=false;ElMessage.success('已保存');await reload()}finally{saving.value=false}}
async function remove(row){try{await ElMessageBox.confirm(`删除编号 ${row.id} 的记录？存在业务引用的记录需要先处理引用。`,'确认删除',{type:'warning',confirmButtonText:'删除',cancelButtonText:'取消'});await removeData(selected.value,row.id);ElMessage.success('已删除');await reload()}catch(e){if(e!=='cancel' && e!=='close')console.error('删除未完成')}}
async function download(){const result=await exportData(selected.value);const url=URL.createObjectURL(new Blob([JSON.stringify(result,null,2)],{type:'application/json;charset=utf-8'}));const a=document.createElement('a');a.href=url;a.download=`campus-${selected.value}.json`;a.click();URL.revokeObjectURL(url)}
onMounted(reload)
</script>
<style scoped>.data-fields{display:grid;grid-template-columns:1fr 1fr;gap:0 20px}@media(max-width:600px){.data-fields{grid-template-columns:1fr}}</style>
