package com.ruoyi.repair;

import java.util.*;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.ruoyi.common.core.domain.entity.SysUser;
import com.ruoyi.common.utils.SecurityUtils;
import com.ruoyi.system.service.ISysUserService;
import static com.ruoyi.repair.RepairStore.*;
import static com.ruoyi.repair.RepairException.require;

@Service
public class RepairIdentity {
    private final RepairStore db;
    private final ISysUserService users;
    public RepairIdentity(RepairStore db, ISysUserService users) { this.db=db; this.users=users; }
    @Transactional
    public Map<String,Object> current(String... roles) {
        Long sysId = SecurityUtils.getUserId();
        Map<String,Object> u = db.one("SELECT * FROM cr_users WHERE sys_user_id=?",sysId);
        if (u==null) {
            db.update("INSERT IGNORE INTO cr_profiles(sys_user_id,created_at) VALUES(?,?)",sysId,System.currentTimeMillis());
            u = db.one("SELECT * FROM cr_users WHERE sys_user_id=?",sysId);
        }
        require(u!=null,401,"登录已失效，请重新登录");
        require(roles.length==0 || Arrays.asList(roles).contains(u.get("role")),403,"当前账号无此权限");
        return publicUser(u);
    }
    public Map<String,Object> publicUser(Map<String,Object> u) {
        return map("id",u.get("id"),"username",u.get("username"),"name",u.get("name"),"role",u.get("role"),"phone",u.get("phone"),"skill",u.get("skill"));
    }
    public static long roleId(String role) { return switch(role) { case "admin" -> 100L; case "worker" ->101L; case "reporter" ->102L; default -> throw new RepairException(400,"角色不合法"); }; }
    @Transactional
    public long create(Map<String,Object> b, boolean self) {
        String username=text(b,"username"), password=text(b,"password"), name=text(b,"name");
        require(username.matches("[A-Za-z0-9_]{3,20}"),400,"账号需为 3~20 位字母、数字或下划线");
        validatePassword(password); require(!name.isEmpty()&&name.length()<=30,400,"姓名需为 1~30 字");
        require(users.selectUserByUserName(username)==null,409,"账号已存在");
        String role=self?"reporter":text(b,"role");
        SysUser s=new SysUser(); s.setUserName(username); s.setNickName(name); s.setPassword(SecurityUtils.encryptPassword(password));
        s.setDeptId(100L); s.setPhonenumber(text(b,"phone")); s.setStatus("0"); s.setRoleIds(new Long[]{roleId(role)});
        require(text(b,"phone").length()<=11,400,"电话最多 11 位");
        users.insertUser(s);
        return db.insert("cr_profiles",map("sys_user_id",s.getUserId(),"skill",b.get("skill"),"created_at",b.getOrDefault("created_at",System.currentTimeMillis())));
    }
    public static void validatePassword(String p) { require(p.length()>=6 && p.length()<=20 && p.getBytes(java.nio.charset.StandardCharsets.UTF_8).length<=72,400,"密码需为 6~20 位，且不超过 72 字节"); }
    @Transactional
    public void edit(long id, Map<String,Object> b) {
        var old=db.one("SELECT * FROM cr_users WHERE id=? FOR UPDATE",id); require(old!=null,404,"用户不存在");
        long sid=number(old.get("sys_user_id")); SysUser s=users.selectUserById(sid);
        String role=text(b,"role");
        if (b.containsKey("role")) {
            roleId(role);
            require(sid!=1 || role.equals("admin"),409,"须保留系统管理员");
            require(!old.get("role").equals("admin")||role.equals("admin")||db.count("SELECT COUNT(*) FROM cr_users WHERE role='admin'")>1,409,"须保留至少一名管理员");
            users.insertUserAuth(sid,new Long[]{roleId(role)});
        }
        if(b.containsKey("username")){String v=text(b,"username");require(v.matches("[A-Za-z0-9_]{3,20}"),400,"账号格式不合法");var duplicate=users.selectUserByUserName(v);require(duplicate==null||duplicate.getUserId().equals(sid),409,"账号已存在");s.setUserName(v);}
        if(b.containsKey("name")){require(!text(b,"name").isEmpty()&&text(b,"name").length()<=30,400,"姓名需为 1~30 字");s.setNickName(text(b,"name"));}
        if(b.containsKey("phone")){require(text(b,"phone").length()<=11,400,"电话最多 11 位");s.setPhonenumber(text(b,"phone"));}
        users.updateUserProfile(s);
        if(b.containsKey("username"))db.update("UPDATE sys_user SET user_name=? WHERE user_id=?",s.getUserName(),sid);
        if(b.containsKey("password")){String p=text(b,"password");validatePassword(p);users.resetUserPwd(sid,SecurityUtils.encryptPassword(p));}
        if(b.containsKey("skill")) db.update("UPDATE cr_profiles SET skill=? WHERE id=?",b.get("skill"),id);
        if(b.containsKey("created_at")) db.update("UPDATE cr_profiles SET created_at=? WHERE id=?",b.get("created_at"),id);
    }
    @Transactional
    public void delete(long id) {
        var old=db.one("SELECT * FROM cr_users WHERE id=? FOR UPDATE",id);require(old!=null,404,"用户不存在");
        long sid=number(old.get("sys_user_id"));
        require(sid!=1,409,"须保留系统管理员");
        require(!old.get("role").equals("admin")||db.count("SELECT COUNT(*) FROM cr_users WHERE role='admin'")>1,409,"须保留至少一名管理员");
        db.update("DELETE FROM cr_profiles WHERE id=?",id);users.deleteUserById(sid);
    }
}
