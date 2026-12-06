package com.ruoyi.repair;

import java.util.*;
import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import static com.ruoyi.repair.RepairStore.*;
import static com.ruoyi.repair.RepairException.require;

@Service
public class RepairData {
    private static final Set<String> EDITABLE = Set.of("users", "locations", "materials");
    private static final Map<String,String> LABELS=new LinkedHashMap<>();
    static{String[] names={"users","locations","materials","orders","order_logs","order_photos","order_materials","attendance","reviews","notifications","admin_audit"};String[] labels={"用户","位置","耗材","工单","工单日志","工单照片","工单耗材","现场签到","评价","通知","管理操作日志"};for(int i=0;i<names.length;i++)LABELS.put(names[i],labels[i]);}
    private final RepairStore db;private final RepairIdentity identity;private final ObjectMapper json;
    public RepairData(RepairStore db,RepairIdentity identity,ObjectMapper json){this.db=db;this.identity=identity;this.json=json;}
    private String table(String name){require(LABELS.containsKey(name),404,"数据表不存在");return "cr_"+name;}
    public List<Map<String,Object>> fields(String name){table(name);if(!EDITABLE.contains(name))return List.of();if(name.equals("users"))return List.of(map("name","username","type","TEXT","required",true,"defaultValue",null),map("name","name","type","TEXT","required",true,"defaultValue",null),map("name","role","type","TEXT","required",true,"defaultValue",null),map("name","phone","type","TEXT","required",false,"defaultValue",null),map("name","skill","type","TEXT","required",false,"defaultValue",null),map("name","created_at","type","INTEGER","required",true,"defaultValue",null));return db.rows("SELECT COLUMN_NAME name,CASE WHEN DATA_TYPE IN ('bigint','int','smallint','tinyint') THEN 'INTEGER' WHEN DATA_TYPE IN ('double','float','decimal') THEN 'REAL' ELSE 'TEXT' END type,(IS_NULLABLE='NO') required,COLUMN_DEFAULT defaultValue FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME=? AND COLUMN_NAME<>'id' ORDER BY ORDINAL_POSITION",table(name));}
    private List<String> columns(String name){table(name);if(name.equals("users"))return List.of("id","username","name","role","phone","skill","created_at");return db.rows("SELECT COLUMN_NAME name FROM information_schema.COLUMNS WHERE TABLE_SCHEMA=DATABASE() AND TABLE_NAME=? ORDER BY ORDINAL_POSITION",table(name)).stream().map(r->str(r.get("name"))).toList();}
    private String select(String name){return String.join(",",columns(name).stream().map(c->"`"+c+"`").toList());}
    public Object catalog(){var rows=new ArrayList<Object>();for(var e:LABELS.entrySet())rows.add(map("key",e.getKey(),"label",e.getValue(),"columns",columns(e.getKey()),"editable",fields(e.getKey()).stream().map(f->f.get("name")).toList(),"readonly",!EDITABLE.contains(e.getKey()),"count",db.count("SELECT COUNT(*) FROM "+table(e.getKey()))));return map("tables",rows);}
    public Object list(String name,String q,int limit,int offset,boolean export){String t=table(name);var cols=columns(name);limit=Math.max(1,Math.min(200,limit));offset=Math.max(0,offset);q=RepairWorkflow.cut(q.trim(),100);String where=q.isEmpty()?"":" WHERE "+String.join(" OR ",cols.stream().map(c->"CAST(`"+c+"` AS CHAR) LIKE ?").toList());List<Object> params=new ArrayList<>();if(!q.isEmpty())for(String c:cols)params.add("%"+q+"%");long total=db.count("SELECT COUNT(*) FROM "+t+where,params.toArray());String sql="SELECT "+select(name)+" FROM "+t+where+" ORDER BY id DESC";if(!export){sql+=" LIMIT ? OFFSET ?";params.add(limit);params.add(offset);}var rows=db.rows(sql,params.toArray());if(export)return map("table",name,"columns",cols,"rows",rows);var fields=fields(name);return map("table",name,"label",LABELS.get(name),"columns",cols,"editable",fields.stream().map(f->f.get("name")).toList(),"fields",fields,"readonly",!EDITABLE.contains(name),"rows",rows,"total",total,"limit",limit,"offset",offset);}
    private Map<String,Object> parse(String name,Map<String,Object>b,boolean create){
        var fields=fields(name);Set<String> allowed=new HashSet<>();for(var f:fields)allowed.add(str(f.get("name")));if(name.equals("users"))allowed.add("password");require(b.keySet().stream().allMatch(allowed::contains),400,"包含不可修改的字段");var values=new LinkedHashMap<String,Object>();
        for(var f:fields){String k=str(f.get("name"));Object v=b.get(k);boolean provided=b.containsKey(k);if(create&&k.equals("created_at")&&!provided){v=System.currentTimeMillis();provided=true;}if(!provided){boolean required=Boolean.TRUE.equals(f.get("required"))||(f.get("required") instanceof Number n&&n.intValue()!=0);require(!create||!required||f.get("defaultValue")!=null,400,"请填写 "+k);continue;}
            boolean required=Boolean.TRUE.equals(f.get("required"))||(f.get("required") instanceof Number n&&n.intValue()!=0);
            if(v==null||str(v).isEmpty()){require(!required,400,k+" 不能为空");values.put(k,null);continue;}
            require(v instanceof String||v instanceof Number,400,k+" 格式不合法");String type=str(f.get("type"));if(type.equals("INTEGER")){try{v=Long.parseLong(str(v));}catch(NumberFormatException e){throw new RepairException(400,k+" 必须是整数");}}else if(type.equals("REAL")){double n=Double.parseDouble(str(v));require(Double.isFinite(n),400,k+" 数值不合法");v=n;}else{v=str(v);require(!required||!str(v).isBlank(),400,k+" 不能为空");}values.put(k,v);
        }
        if(name.equals("users")&&b.containsKey("password"))values.put("password",b.get("password"));require(!values.isEmpty(),400,"没有可修改的字段");
        if(values.containsKey("lat"))coordinate(values.get("lat"),-90,90);if(values.containsKey("lng"))coordinate(values.get("lng"),-180,180);
        return values;
    }
    private void audit(Map<String,Object> actor,String action,String table,long id,Collection<String> fields){try{db.insert("cr_admin_audit",map("actor_id",actor.get("id"),"actor_name",actor.get("username"),"action",action,"target_table",table,"target_id",id,"fields",json.writeValueAsString(fields),"created_at",System.currentTimeMillis()));}catch(JsonProcessingException e){throw new IllegalStateException(e);}}
    @Transactional public Object write(String name,Long id,Map<String,Object>b,Map<String,Object>actor){String t=table(name);require(EDITABLE.contains(name),403,"流程记录为只读，请通过对应业务操作修改");var values=parse(name,b,id==null);boolean creating=id==null;if(!creating)require(db.count("SELECT COUNT(*) FROM "+t+" WHERE id=?",id)>0,404,"记录不存在");if(name.equals("users")){if(creating)id=identity.create(values,false);else identity.edit(id,values);}else if(creating)id=db.insert(t,values);else{var args=new ArrayList<>(values.values());args.add(id);db.update("UPDATE "+t+" SET "+String.join(",",values.keySet().stream().map(k->"`"+k+"`=?").toList())+" WHERE id=?",args.toArray());}audit(actor,creating?"create":"update",name,id,values.keySet());return map("row",db.one("SELECT "+select(name)+" FROM "+t+" WHERE id=?",id));}
    @Transactional public Object delete(String name,long id,Map<String,Object>actor){String t=table(name);require(EDITABLE.contains(name),403,"流程记录为只读，请通过对应业务操作修改");require(db.count("SELECT COUNT(*) FROM "+t+" WHERE id=?",id)>0,404,"记录不存在");if(name.equals("users"))identity.delete(id);else db.update("DELETE FROM "+t+" WHERE id=?",id);audit(actor,"delete",name,id,List.of());return map("ok",true);}
}
