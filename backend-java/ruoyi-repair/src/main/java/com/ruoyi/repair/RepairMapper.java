package com.ruoyi.repair;

import java.util.*;
import org.apache.ibatis.annotations.*;

@Mapper
public interface RepairMapper {
    String FROM = " FROM cr_orders o LEFT JOIN cr_locations l ON l.id=o.location_id"
            + " JOIN cr_profiles rp ON rp.id=o.reporter_id JOIN sys_user r ON r.user_id=rp.sys_user_id"
            + " LEFT JOIN cr_profiles wp ON wp.id=o.worker_id LEFT JOIN sys_user w ON w.user_id=wp.sys_user_id";
    String SELECT = "SELECT o.*,l.building,l.room,r.nick_name reporter_name,r.phonenumber reporter_phone,"
            + "w.nick_name worker_name,w.phonenumber worker_phone,"
            + "(SELECT COUNT(*) FROM cr_order_photos p WHERE p.order_id=o.id AND p.kind='report') photo_count" + FROM;
    @Select(SELECT + " WHERE o.id=#{id}")
    Map<String,Object> detail(long id);
    @Update("UPDATE cr_orders SET status='assigned',worker_id=#{worker},assigned_at=#{now} WHERE id=#{id} AND status='open'")
    int grab(@Param("id") long id,@Param("worker") long worker,@Param("now") long now);
}
