package com.ruoyi.repair;

import java.sql.PreparedStatement;
import java.sql.Statement;
import java.util.*;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.support.GeneratedKeyHolder;
import org.springframework.stereotype.Component;

@Component
public class RepairStore {
    public final JdbcTemplate jdbc;
    public RepairStore(JdbcTemplate jdbc) { this.jdbc = jdbc; }
    public List<Map<String,Object>> rows(String sql, Object... args) { return jdbc.queryForList(sql, args); }
    public Map<String,Object> one(String sql, Object... args) { var r = rows(sql, args); return r.isEmpty() ? null : r.get(0); }
    public long count(String sql, Object... args) { Long n = jdbc.queryForObject(sql, Long.class, args); return n == null ? 0 : n; }
    public int update(String sql, Object... args) { return jdbc.update(sql,args); }
    public long insert(String table, Map<String,Object> values) {
        var cols = new ArrayList<>(values.keySet());
        var keys = new GeneratedKeyHolder();
        jdbc.update(c -> {
            PreparedStatement p = c.prepareStatement("INSERT INTO " + table + " (`" + String.join("`,`",cols) + "`) VALUES (" + String.join(",",Collections.nCopies(cols.size(),"?")) + ")", Statement.RETURN_GENERATED_KEYS);
            for (int i = 0; i < cols.size(); i++) p.setObject(i+1, values.get(cols.get(i)));
            return p;
        }, keys);
        return Objects.requireNonNull(keys.getKey()).longValue();
    }
    public static Map<String,Object> map(Object... kv) { var m = new LinkedHashMap<String,Object>(); for (int i=0;i<kv.length;i+=2) m.put((String)kv[i],kv[i+1]); return m; }
    public static long number(Object v) { return ((Number)v).longValue(); }
    public static String str(Object v) { return v == null ? "" : String.valueOf(v); }
    public static String text(Map<String,?> b, String k) { return str(b.get(k)).trim(); }
    public static long id(Object v) {
        try { String s = str(v); long n = Long.parseLong(s); RepairException.require(n>0,400,"编号不合法"); return n; }
        catch (NumberFormatException e) { throw new RepairException(400,"编号不合法"); }
    }
    public static Double coordinate(Object v, double min, double max) {
        if (v == null || str(v).isEmpty()) return null;
        double n = Double.parseDouble(str(v));
        RepairException.require(Double.isFinite(n) && n>=min && n<=max,400,"坐标不合法"); return n;
    }
}
