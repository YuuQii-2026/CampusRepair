package com.ruoyi.repair;

import java.io.IOException;
import java.util.*;
import jakarta.servlet.http.HttpServletRequest;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.ruoyi.common.annotation.Anonymous;
import com.ruoyi.framework.web.service.SysLoginService;
import com.ruoyi.framework.web.service.TokenService;
import com.ruoyi.common.core.domain.model.LoginUser;
import com.ruoyi.framework.web.service.UserDetailsServiceImpl;
import com.ruoyi.system.service.ISysUserService;
import org.springframework.core.io.Resource;
import org.springframework.http.CacheControl;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.*;
import static com.ruoyi.repair.RepairStore.*;
import static com.ruoyi.repair.RepairException.require;

@RestController
public class RepairController {
    private final RepairStore db;private final RepairWorkflow flow;private final RepairIdentity identity;private final RepairClassifier classifier;private final RepairFiles files;private final ObjectMapper json;private final SysLoginService login;private final TokenService tokens;private final ISysUserService sysUsers;private final UserDetailsServiceImpl details;
    public RepairController(RepairStore db,RepairWorkflow flow,RepairIdentity identity,RepairClassifier classifier,RepairFiles files,ObjectMapper json,SysLoginService login,TokenService tokens,ISysUserService sysUsers,UserDetailsServiceImpl details){this.db=db;this.flow=flow;this.identity=identity;this.classifier=classifier;this.files=files;this.json=json;this.login=login;this.tokens=tokens;this.sysUsers=sysUsers;this.details=details;}
    @Anonymous @GetMapping("/health") public Object health(){return map("ok",true,"time",System.currentTimeMillis(),"stack","Java / Spring Boot / RuoYi / MySQL / Redis");}
    @Anonymous @PostMapping("/auth/login") public Object login(@RequestBody Map<String,Object>b){String name=text(b,"username"),pw=text(b,"password");require(!name.isEmpty()&&!pw.isEmpty(),400,"请输入账号和密码");String token;try{token=login.login(name,pw,"","");}catch(Exception e){throw new RepairException(401,"账号或密码错误或暂时锁定，请稍后重试");}var u=db.one("SELECT * FROM cr_users WHERE username=?",name);if(u==null){var s=sysUsers.selectUserByUserName(name);db.update("INSERT IGNORE INTO cr_profiles(sys_user_id,created_at) VALUES(?,?)",s.getUserId(),System.currentTimeMillis());u=db.one("SELECT * FROM cr_users WHERE username=?",name);}return map("token",token,"user",identity.publicUser(u));}
    @Anonymous @PostMapping("/auth/register") public Object register(@RequestBody Map<String,Object>b){long id=identity.create(b,true);var u=db.one("SELECT * FROM cr_users WHERE id=?",id);LoginUser principal=(LoginUser)details.createLoginUser(sysUsers.selectUserByUserName(text(b,"username")));return ResponseEntity.status(201).body(map("token",tokens.createToken(principal),"user",identity.publicUser(u)));}
    @GetMapping("/auth/me") public Object me(){return map("user",identity.current());}
    @GetMapping("/meta") public Object meta(){identity.current();return flow.meta();}
    @PostMapping("/meta/classify") public Object classify(HttpServletRequest r)throws IOException{identity.current();var p=photos(r);files.validate(p);return classifier.classify(body(r),p,false);}
    @GetMapping("/orders")
    public Object mine(@RequestParam(required=false) String status,
            @RequestParam(defaultValue="500") int limit, @RequestParam(defaultValue="0") int offset) {
        return personalOrders("reporter", "reporter_id", status, limit, offset);
    }
    @GetMapping("/orders/{id}") public Object detail(@PathVariable long id){return map("order",flow.visible(id,identity.current()));}
    @GetMapping("/uploads/{name}")
    public ResponseEntity<Resource> photo(@PathVariable String name) {
        var user = identity.current();
        RepairFiles.requirePhotoName(name);
        flow.requirePhotoAccess(name, user);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .contentType(files.mediaType(name)).body(files.read(name));
    }
    @PostMapping("/orders") public Object create(HttpServletRequest r)throws IOException{var u=identity.current("reporter");var b=body(r);var p=photos(r);files.validate(p);return ResponseEntity.status(201).body(map("order",flow.create(b,p,classifier.classify(b,p,true),number(u.get("id")))));}
    @PostMapping("/orders/{id}/review") public Object review(@PathVariable long id,@RequestBody Map<String,Object>b){return map("order",flow.review(id,number(identity.current("reporter").get("id")),b));}
    @GetMapping("/worker/pool")
    public Object pool(@RequestParam(defaultValue="500") int limit, @RequestParam(defaultValue="0") int offset) {
        identity.current("worker");
        return flow.page("o.status='open'", List.of(), true, limit, offset);
    }
    @GetMapping("/worker/orders")
    public Object work(@RequestParam(required=false) String status,
            @RequestParam(defaultValue="500") int limit, @RequestParam(defaultValue="0") int offset) {
        return personalOrders("worker", "worker_id", status, limit, offset);
    }
    private Object personalOrders(String role, String ownerColumn, String state, int limit, int offset) {
        Object uid = identity.current(role).get("id");
        String where = "o." + ownerColumn + "=?";
        return status(state).isEmpty()
                ? flow.page(where, List.of(uid), false, limit, offset)
                : flow.page(where + " AND o.status=?", List.of(uid, state), false, limit, offset);
    }
    @PostMapping("/worker/orders/{id}/grab") public Object grab(@PathVariable long id){return map("order",flow.grab(id,identity.current("worker")));}
    @PostMapping("/worker/orders/{id}/checkin") public Object checkin(@PathVariable long id,@RequestBody(required=false)Map<String,Object>b){return map("order",flow.checkin(id,number(identity.current("worker").get("id")),safe(b)));}
    @PostMapping("/worker/orders/{id}/photos") public Object photos(@PathVariable long id,HttpServletRequest r)throws IOException{return map("order",flow.photos(id,number(identity.current("worker").get("id")),photos(r)));}
    @PostMapping("/worker/orders/{id}/materials") public Object materials(@PathVariable long id,@RequestBody Map<String,Object>b){return map("order",flow.materials(id,number(identity.current("worker").get("id")),b));}
    @PostMapping("/worker/orders/{id}/complete") public Object complete(@PathVariable long id,@RequestBody(required=false)Map<String,Object>b){return map("order",flow.complete(id,number(identity.current("worker").get("id")),safe(b)));}
    @GetMapping("/admin/orders")
    public Object all(@RequestParam(required=false) String status, @RequestParam(required=false) String overdue,
            @RequestParam(required=false) String priority, @RequestParam(defaultValue="") String q,
            @RequestParam(defaultValue="500") int limit, @RequestParam(defaultValue="0") int offset) {
        identity.current("admin");
        List<Object> args = new ArrayList<>();
        StringBuilder where = new StringBuilder("1=1");
        if (!status(status).isEmpty()) { where.append(" AND o.status=?"); args.add(status); }
        if ("1".equals(overdue)) where.append(" AND o.overdue=1");
        if (priority != null && !priority.isEmpty()) {
            require(List.of("normal", "urgent").contains(priority),400,"优先级不合法");
            where.append(" AND o.priority=?"); args.add(priority);
        }
        String keyword = RepairWorkflow.cut(q.trim(), 100);
        if (!keyword.isEmpty()) {
            where.append(" AND LOCATE(?,CONCAT_WS(' ',o.order_no,o.description,l.building,l.room,o.location_text,r.nick_name))>0");
            args.add(keyword);
        }
        return flow.page(where.toString(), args, false, limit, offset);
    }
    @GetMapping("/admin/workers") public Object workers(){identity.current("admin");return map("workers",flow.workers(null));}
    @PostMapping("/admin/orders/{id}/assign") public Object assign(@PathVariable long id,@RequestBody(required=false)Map<String,Object>b){return flow.assign(id,number(identity.current("admin").get("id")),safe(b));}
    @PostMapping("/admin/orders/{id}/reassign")
    public Object reassign(@PathVariable long id, @RequestBody Map<String,Object> body) {
        return flow.reassign(id, number(identity.current("admin").get("id")), id(body.get("workerId")), id(body.get("previousWorkerId")));
    }
    @PostMapping("/admin/orders/{id}/open") public Object open(@PathVariable long id){return map("order",flow.open(id,number(identity.current("admin").get("id"))));}
    @PostMapping("/admin/orders/{id}/urge") public Object urge(@PathVariable long id,@RequestBody(required=false)Map<String,Object>b){return map("order",flow.urge(id,number(identity.current("admin").get("id")),safe(b)));}
    @GetMapping("/admin/stats/overview") public Object overview(){identity.current("admin");return flow.overview();}
    @GetMapping("/admin/stats/damage") public Object damage(@RequestParam(defaultValue="category")String by){identity.current("admin");return flow.damage(by);}
    @GetMapping("/admin/stats/workers") public Object performance(){identity.current("admin");return map("workers",flow.performance());}
    @GetMapping("/notifications") public Object notifications(){var u=identity.current();return map("notifications",db.rows("SELECT * FROM cr_notifications WHERE user_id=? ORDER BY id DESC LIMIT 100",u.get("id")),"unread",db.count("SELECT COUNT(*) FROM cr_notifications WHERE user_id=? AND is_read=0",u.get("id")));}
    @PostMapping("/notifications/read") public Object readAll(){db.update("UPDATE cr_notifications SET is_read=1 WHERE user_id=?",identity.current().get("id"));return map("ok",true);}
    @PostMapping("/notifications/{id}/read") public Object read(@PathVariable long id){long uid=number(identity.current().get("id"));require(db.count("SELECT COUNT(*) FROM cr_notifications WHERE id=? AND user_id=?",id,uid)>0,404,"通知不存在");db.update("UPDATE cr_notifications SET is_read=1 WHERE id=? AND user_id=?",id,uid);return map("ok",true);}
    private static String status(String s){if(s==null||s.isEmpty())return "";require(RepairWorkflow.STATUSES.contains(s),400,"状态不合法");return s;}
    private static Map<String,Object> safe(Map<String,Object>b){return b==null?Map.of():b;}
    @SuppressWarnings("unchecked") private Map<String,Object> body(HttpServletRequest r)throws IOException{if(r instanceof MultipartHttpServletRequest){var b=new HashMap<String,Object>();r.getParameterMap().forEach((k,v)->b.put(k,v[0]));return b;}return json.readValue(r.getInputStream(),Map.class);}
    private List<MultipartFile> photos(HttpServletRequest r){return r instanceof MultipartHttpServletRequest m?m.getFiles("photos"):List.of();}
}
