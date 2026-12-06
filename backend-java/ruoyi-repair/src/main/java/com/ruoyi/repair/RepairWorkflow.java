package com.ruoyi.repair;

import java.io.IOException;
import java.time.*;
import java.util.*;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.multipart.MultipartFile;
import static com.ruoyi.repair.RepairStore.*;
import static com.ruoyi.repair.RepairException.require;

@Service
public class RepairWorkflow {
    public static final List<String> CATEGORIES=List.of("水电","门窗","家具","网络","空调","照明","其他");
    public static final List<String> STATUSES=List.of("pending","open","assigned","processing","done","reviewed");
    private final RepairStore db; private final RepairMapper mapper; private final RepairFiles files;
    @Value("${repair.sla.urgent-minutes:120}") private long urgent;
    @Value("${repair.sla.normal-minutes:1440}") private long normal;
    public RepairWorkflow(RepairStore db,RepairMapper mapper,RepairFiles files){this.db=db;this.mapper=mapper;this.files=files;}
    public Map<String,Object> location(Map<String,Object> o){if(o!=null)o.put("location",o.get("building")!=null&&o.get("room")!=null?o.get("building")+" "+o.get("room"):o.getOrDefault("location_text","未填写"));return o;}
    @Transactional(readOnly=true)
    public Map<String,Object> page(String where, List<Object> args, boolean pool, int limit, int offset) {
        require(limit >= 1 && limit <= 500 && offset >= 0,400,"分页参数不合法");
        String condition = " WHERE " + where;
        long total = db.count("SELECT COUNT(*)" + RepairMapper.FROM + condition, args.toArray());
        String sort = pool ? "(o.priority='urgent') DESC,o.due_at,o.id" : "o.created_at DESC,o.id DESC";
        var pageArgs = new ArrayList<>(args);
        pageArgs.add(limit);
        pageArgs.add(offset);
        var rows = db.rows(RepairMapper.SELECT + condition + " ORDER BY " + sort + " LIMIT ? OFFSET ?", pageArgs.toArray());
        rows.forEach(this::location);
        return map("orders",rows,"total",total,"limit",limit,"offset",offset);
    }
    public Map<String,Object> detail(long id){
        var o=location(mapper.detail(id));require(o!=null,404,"工单不存在");
        return addDetails(o, id);
    }
    private Map<String,Object> addDetails(Map<String,Object> o, long id) {
        o.put("photos",db.rows("SELECT id,kind,CONCAT('/uploads/',path) url,created_at FROM cr_order_photos WHERE order_id=? ORDER BY id",id));
        o.put("logs",db.rows("SELECT g.id,g.action,g.note,g.created_at,s.nick_name actor_name FROM cr_order_logs g LEFT JOIN cr_profiles p ON g.actor_id=p.id LEFT JOIN sys_user s ON s.user_id=p.sys_user_id WHERE g.order_id=? ORDER BY g.id",id));
        o.put("materials",db.rows("SELECT m.name,m.unit,om.quantity FROM cr_order_materials om JOIN cr_materials m ON m.id=om.material_id WHERE om.order_id=? ORDER BY om.id",id));
        o.put("review",db.one("SELECT rating,comment,created_at FROM cr_reviews WHERE order_id=?",id));return o;
    }
    public Map<String,Object> visible(long id, Map<String,Object> user) {
        var order = mapper.detail(id);
        require(order != null && canView(order, user),404,"工单不存在");
        return addDetails(location(order), id);
    }
    public void requirePhotoAccess(String name, Map<String,Object> user) {
        var orders = db.rows("SELECT o.status,o.reporter_id,o.worker_id FROM cr_order_photos p"
                + " JOIN cr_orders o ON o.id=p.order_id WHERE p.path=? AND BINARY p.path=BINARY ?",name,name);
        require(orders.stream().anyMatch(order -> canView(order, user)),404,"照片不存在");
    }
    private boolean canView(Map<String,Object> order, Map<String,Object> user) {
        long uid = number(user.get("id"));
        return switch (str(user.get("role"))) {
            case "admin" -> true;
            case "reporter" -> number(order.get("reporter_id")) == uid;
            case "worker" -> "open".equals(order.get("status"))
                    || (order.get("worker_id") != null && number(order.get("worker_id")) == uid);
            default -> false;
        };
    }
    public Map<String,Object> lock(long id){var o=db.one("SELECT * FROM cr_orders WHERE id=? FOR UPDATE",id);require(o!=null,404,"工单不存在");return o;}
    public Map<String,Object> own(long id,long uid,String...statuses){var o=lock(id);require(o.get("worker_id")!=null&&number(o.get("worker_id"))==uid,404,"工单不存在或不属于你");require(Arrays.asList(statuses).contains(o.get("status")),409,"当前工单状态不允许此操作，请先签到并检查进度");return o;}
    public void log(long id,Object actor,String action,Object note){db.insert("cr_order_logs",map("order_id",id,"actor_id",actor,"action",action,"note",note,"created_at",System.currentTimeMillis()));}
    public void notify(Object uid,Object oid,String type,String title,String body){if(uid!=null)db.insert("cr_notifications",map("user_id",uid,"order_id",oid,"type",type,"title",title,"body",body,"is_read",0,"created_at",System.currentTimeMillis()));}
    public void admins(long id,String type,String title,String body){for(var u:db.rows("SELECT id FROM cr_users WHERE role='admin'"))notify(u.get("id"),id,type,title,body);}
    public List<Map<String,Object>> workers(String category){
        var all=db.rows("SELECT u.id,u.name,u.phone,u.skill,(SELECT COUNT(*) FROM cr_orders o WHERE o.worker_id=u.id AND o.status IN('assigned','processing')) active_count FROM cr_users u JOIN sys_user s ON s.user_id=u.sys_user_id WHERE u.role='worker' AND s.status='0' ORDER BY active_count,u.id");
        if(category==null)return all;
        var matching=all.stream().filter(w->str(w.get("skill")).contains(category)).toList();return matching.isEmpty()?all:matching;
    }
    @Transactional(rollbackFor=Exception.class)
    public Map<String,Object> create(Map<String,Object> b,List<MultipartFile> photos,Map<String,Object> ai,long uid)throws IOException{
        String description=text(b,"description"),priority=text(b,"priority");if(priority.isEmpty())priority="normal";
        require(description.length()>=2&&description.length()<=500,400,"故障描述需为 2~500 字");require(List.of("normal","urgent").contains(priority),400,"优先级不合法");
        Long lid=text(b,"locationId").isEmpty()?null:id(b.get("locationId"));if(lid!=null)require(db.count("SELECT COUNT(*) FROM cr_locations WHERE id=?",lid)>0,400,"报修位置不存在");
        String lt=text(b,"locationText");require(lid!=null||!lt.isEmpty(),400,"请选择或填写报修位置");require(lt.length()<=100,400,"位置描述不能超过 100 字");
        Double lat=coordinate(b.get("lat"),-90,90),lng=coordinate(b.get("lng"),-180,180);require((lat==null)==(lng==null),400,"纬度和经度需同时提供");
        String category=text(b,"category");if(category.isEmpty())category=str(ai.get("category"));require(CATEGORIES.contains(category),400,"故障类别不合法");
        files.validate(photos);long now=System.currentTimeMillis();
        long oid=db.insert("cr_orders",map("order_no","BX"+now+UUID.randomUUID().toString().substring(0,6),"reporter_id",uid,"location_id",lid,"location_text",lt.isEmpty()?null:lt,"lat",lat,"lng",lng,"category",category,"description",description,"priority",priority,"status","open","ai_category",ai.get("category"),"ai_confidence",ai.get("confidence"),"ai_summary",ai.get("summary"),"created_at",now,"due_at",now+(priority.equals("urgent")?urgent:normal)*60000));
        for(var p:photos)db.insert("cr_order_photos",map("order_id",oid,"kind","report","path",files.save(p),"created_at",now));
        log(oid,uid,"提交报修",category);log(oid,null,"进入工单广场",null);admins(oid,"new_order","收到新的报修工单",category+" · "+description);
        for(var w:workers(category))notify(w.get("id"),oid,"pool","工单广场有新工单",category+" · "+description);
        return detail(oid);
    }
    @Transactional public Map<String,Object> grab(long oid,Map<String,Object> u){long uid=number(u.get("id"));require(mapper.grab(oid,uid,System.currentTimeMillis())==1,409,"工单已被接取或已离开工单广场");var o=lock(oid);log(oid,uid,"维修人员抢单",str(u.get("name")));notify(o.get("reporter_id"),oid,"progress","维修人员已接单",str(u.get("name")));return detail(oid);}
    @Transactional
    public Map<String,Object> checkin(long oid, long uid, Map<String,Object> body) {
        var order = own(oid,uid,"assigned","processing");
        Double lat = coordinate(body.get("lat"),-90,90), lng = coordinate(body.get("lng"),-180,180);
        require((lat == null) == (lng == null),400,"纬度和经度需同时提供");
        long assignedAt = order.get("assigned_at") == null ? 0 : number(order.get("assigned_at"));
        require(db.count("SELECT COUNT(*) FROM cr_attendance WHERE worker_id=? AND order_id=? AND created_at>=?",
                uid,oid,assignedAt) == 0,409,"该次指派已签到");
        long now = Math.max(System.currentTimeMillis(), assignedAt);
        db.insert("cr_attendance",map("worker_id",uid,"order_id",oid,"lat",lat,"lng",lng,"created_at",now));
        db.update("UPDATE cr_orders SET status='processing',started_at=COALESCE(started_at,?) WHERE id=?",now,oid);
        log(oid,uid,"现场签到",lat == null ? "未获取到定位" : lat + ", " + lng);
        notify(order.get("reporter_id"),oid,"progress","维修人员已到场","工单正在处理中");
        return detail(oid);
    }
    @Transactional(rollbackFor=Exception.class) public Map<String,Object> photos(long oid,long uid,List<MultipartFile> photos)throws IOException{own(oid,uid,"processing");require(!photos.isEmpty(),400,"请选择要上传的照片");files.validate(photos);for(var p:photos)db.insert("cr_order_photos",map("order_id",oid,"kind","repair","path",files.save(p),"created_at",System.currentTimeMillis()));log(oid,uid,"上传维修结果照片",photos.size()+" 张");return detail(oid);}
    @Transactional public Map<String,Object> materials(long oid,long uid,Map<String,Object>b){own(oid,uid,"processing");Object value=b.get("items");require(value instanceof List<?> && !((List<?>)value).isEmpty()&&((List<?>)value).size()<=20,400,"请填写 1~20 项耗材清单");for(var it:(List<?>)value){require(it instanceof Map,400,"耗材格式不合法");var item=(Map<?,?>)it;long mid=id(item.get("materialId"));double qty=Double.parseDouble(str(item.get("quantity")));require(qty>=1&&qty<=999&&qty==Math.floor(qty),400,"数量需为 1~999 的整数");require(db.count("SELECT COUNT(*) FROM cr_materials WHERE id=?",mid)>0,400,"耗材不存在");db.insert("cr_order_materials",map("order_id",oid,"material_id",mid,"quantity",(int)qty,"created_at",System.currentTimeMillis()));}log(oid,uid,"登记维保耗材",((List<?>)value).size()+" 项");return detail(oid);}
    @Transactional
    public Map<String,Object> complete(long oid, long uid, Map<String,Object> body) {
        var order = own(oid,uid,"processing");
        require(db.count("SELECT COUNT(*) FROM cr_order_photos WHERE order_id=? AND kind='repair'",oid) > 0,
                409,"请先上传维修结果照片");
        long now = System.currentTimeMillis();
        if (now >= number(order.get("due_at")) && number(order.get("overdue")) == 0) {
            recordSlaAlert(order, true);
        }
        db.update("UPDATE cr_orders SET status='done',done_at=? WHERE id=?",now,oid);
        log(oid,uid,"维修完成",cut(text(body,"note"),300));
        notify(order.get("reporter_id"),oid,"done","维修已完成，请评价",str(order.get("order_no")));
        return detail(oid);
    }
    void recordSlaAlert(Map<String,Object> order, boolean late) {
        long oid = number(order.get("id"));
        db.update("UPDATE cr_orders SET warned=1,overdue=? WHERE id=?",late ? 1 : 0,oid);
        String type = late ? "overdue" : "warning";
        String title = late ? "工单已超时" : "工单即将超时";
        String orderNo = str(order.get("order_no"));
        log(oid,null,late ? "工单超时" : "超时预警",title);
        admins(oid,type,title,orderNo);
        notify(order.get("worker_id"),oid,type,title,orderNo);
        if (late) notify(order.get("reporter_id"),oid,type,"您的报修工单处理超时",
                "处理时限已过，请查看工单进度");
    }
    @Transactional public Map<String,Object> review(long oid,long uid,Map<String,Object>b){var o=lock(oid);require(number(o.get("reporter_id"))==uid,404,"工单不存在");require(o.get("status").equals("done"),409,"维修完成后才能评价，且只能评价一次");double r=Double.parseDouble(str(b.get("rating")));require(r>=1&&r<=5&&r==Math.floor(r),400,"评分需为 1~5 的整数");String comment=cut(text(b,"comment"),300);db.insert("cr_reviews",map("order_id",oid,"reporter_id",uid,"worker_id",o.get("worker_id"),"rating",(int)r,"comment",comment,"created_at",System.currentTimeMillis()));db.update("UPDATE cr_orders SET status='reviewed' WHERE id=?",oid);log(oid,uid,"服务评价",(int)r+" 星："+comment);notify(o.get("worker_id"),oid,"review","收到新的服务评价",(int)r+" 星");return detail(oid);}
    @Transactional public Map<String,Object> assign(long oid,long admin,Map<String,Object>b){var o=lock(oid);require(List.of("pending","open").contains(o.get("status")),409,"只有待派单或工单广场工单可以指派");boolean manual=!text(b,"workerId").isEmpty();var ws=workers(manual?null:str(o.get("category")));require(!ws.isEmpty(),409,"当前没有可用的维修人员");long wid=manual?id(b.get("workerId")):number(ws.get(0).get("id"));var worker=ws.stream().filter(w->number(w.get("id"))==wid).findFirst().orElseThrow(()->new RepairException(400,"维修人员不存在或已停用"));db.update("UPDATE cr_orders SET status='assigned',worker_id=?,assigned_at=? WHERE id=?",wid,System.currentTimeMillis(),oid);log(oid,admin,manual?"手动派单":"智能派单",str(worker.get("name")));notify(wid,oid,"assigned","收到新的维修工单",str(o.get("order_no")));notify(o.get("reporter_id"),oid,"progress","工单已指派",str(worker.get("name")));return map("order",detail(oid),"assignedTo",map("id",wid,"name",worker.get("name")),"mode",manual?"manual":"auto");}
    @Transactional
    public Map<String,Object> reassign(long oid, long admin, long workerId, long previousWorkerId) {
        var order = lock(oid);
        require(List.of("assigned","processing").contains(order.get("status")),409,"只有在办工单可以转派");
        require(order.get("worker_id") != null && number(order.get("worker_id")) == previousWorkerId,
                409,"维修人员已变更，请刷新工单后重试");
        require(workerId != previousWorkerId,400,"请选择其他维修人员");
        var worker = workers(null).stream().filter(row -> number(row.get("id")) == workerId).findFirst()
                .orElseThrow(() -> new RepairException(400,"维修人员不存在或已停用"));
        var latest = db.one("SELECT COALESCE(MAX(created_at),0) last_checkin FROM cr_attendance WHERE order_id=?",oid);
        long assignedAt = Math.max(System.currentTimeMillis(), number(latest.get("last_checkin")) + 1);
        db.update("UPDATE cr_orders SET status='assigned',worker_id=?,assigned_at=?,started_at=NULL WHERE id=?",
                workerId,assignedAt,oid);
        String name = str(worker.get("name"));
        var previous = db.one("SELECT s.nick_name FROM cr_profiles p JOIN sys_user s ON s.user_id=p.sys_user_id WHERE p.id=?",previousWorkerId);
        log(oid,admin,"管理员转派",str(previous.get("nick_name")) + " → " + name);
        String orderNo = str(order.get("order_no"));
        notify(previousWorkerId,oid,"progress","维修工单已转派",orderNo);
        notify(workerId,oid,"assigned","收到转派的维修工单",orderNo);
        notify(order.get("reporter_id"),oid,"progress","工单已转派",name);
        return map("order",detail(oid));
    }
    @Transactional public Map<String,Object> open(long oid,long admin){var o=lock(oid);require(o.get("status").equals("pending"),409,"只有历史待派单工单可以进入工单广场");db.update("UPDATE cr_orders SET status='open' WHERE id=?",oid);log(oid,admin,"进入工单广场",null);for(var w:workers(str(o.get("category"))))notify(w.get("id"),oid,"pool","工单广场有新工单",str(o.get("order_no")));return detail(oid);}
    @Transactional public Map<String,Object> urge(long oid,long admin,Map<String,Object>b){var o=lock(oid);require(List.of("open","assigned","processing").contains(o.get("status")),409,"当前状态的工单无需督办");db.update("UPDATE cr_orders SET urge_count=urge_count+1 WHERE id=?",oid);String note=cut(text(b,"note"),200);log(oid,admin,"管理员督办",note);if(o.get("worker_id")!=null)notify(o.get("worker_id"),oid,"urge","管理员督办提醒",note);else for(var w:workers(str(o.get("category"))))notify(w.get("id"),oid,"urge","管理员督办提醒",note);return detail(oid);}
    public static String cut(String s,int max){return s.substring(0,Math.min(s.length(),max));}
    public Map<String,Object> meta(){var buildings=new LinkedHashMap<String,List<Map<String,Object>>>();for(var r:db.rows("SELECT * FROM cr_locations ORDER BY building,room"))buildings.computeIfAbsent(str(r.get("building")),k->new ArrayList<>()).add(map("id",r.get("id"),"room",r.get("room")));return map("categories",CATEGORIES,"buildings",buildings.entrySet().stream().map(e->map("building",e.getKey(),"rooms",e.getValue())).toList(),"materials",db.rows("SELECT id,name,unit FROM cr_materials ORDER BY id"));}
    public Map<String,Object> overview(){var statuses=new LinkedHashMap<String,Object>();STATUSES.forEach(s->statuses.put(s,0));for(var r:db.rows("SELECT status,COUNT(*) total FROM cr_orders GROUP BY status"))statuses.put(str(r.get("status")),r.get("total"));long start=LocalDate.now(ZoneId.of("Asia/Shanghai")).atStartOfDay(ZoneId.of("Asia/Shanghai")).toInstant().toEpochMilli();return map("total",db.count("SELECT COUNT(*) FROM cr_orders"),"byStatus",statuses,"todayNew",db.count("SELECT COUNT(*) FROM cr_orders WHERE created_at>=?",start),"overdueActive",db.count("SELECT COUNT(*) FROM cr_orders WHERE overdue=1 AND status IN('pending','open','assigned','processing')"),"overdueTotal",db.count("SELECT COUNT(*) FROM cr_orders WHERE overdue=1"),"avgRating",db.one("SELECT ROUND(AVG(rating),2) value FROM cr_reviews").get("value"));}
    public Map<String,Object> damage(String by){String expr=switch(by){case "building"->"COALESCE(l.building,'其他位置')";case "category"->"o.category";case "month"->"DATE_FORMAT(FROM_UNIXTIME(o.created_at/1000),'%Y-%m')";default->throw new RepairException(400,"by 只能是 building、category 或 month");};return map("by",by,"items",db.rows("SELECT "+expr+" label,COUNT(*) total FROM cr_orders o LEFT JOIN cr_locations l ON l.id=o.location_id GROUP BY label ORDER BY "+(by.equals("month")?"label":"total DESC,label")));}
    public List<Map<String,Object>> performance(){var rows=db.rows("SELECT u.id,u.name,u.phone,u.skill,(SELECT COUNT(*) FROM cr_orders o WHERE o.worker_id=u.id AND o.status IN('done','reviewed')) done_count,(SELECT COUNT(*) FROM cr_orders o WHERE o.worker_id=u.id AND o.status IN('assigned','processing')) active_count,(SELECT ROUND(AVG((o.done_at-o.assigned_at)/60000.0),1) FROM cr_orders o WHERE o.worker_id=u.id AND o.done_at IS NOT NULL) avg_minutes,(SELECT ROUND(AVG(r.rating),2) FROM cr_reviews r WHERE r.worker_id=u.id) avg_rating,(SELECT COUNT(*) FROM cr_orders o WHERE o.worker_id=u.id AND o.overdue=1) overdue_count,(SELECT COUNT(*) FROM cr_attendance a WHERE a.worker_id=u.id) checkin_count,(SELECT COUNT(DISTINCT DATE(FROM_UNIXTIME(a.created_at/1000))) FROM cr_attendance a WHERE a.worker_id=u.id) checkin_days,(SELECT MAX(a.created_at) FROM cr_attendance a WHERE a.worker_id=u.id) last_checkin FROM cr_users u WHERE u.role='worker' ORDER BY done_count DESC,u.id");for(var r:rows){long total=number(r.get("done_count"))+number(r.get("active_count"));r.put("overdue_rate",total==0?0:Math.round(number(r.get("overdue_count"))*100.0/total)/100.0);}return rows;}
}
