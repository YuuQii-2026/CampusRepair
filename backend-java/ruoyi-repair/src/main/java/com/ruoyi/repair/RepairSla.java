package com.ruoyi.repair;

import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import static com.ruoyi.repair.RepairStore.number;

@Service
public class RepairSla {
    private final RepairStore db;private final RepairWorkflow flow;
    public RepairSla(RepairStore db,RepairWorkflow flow){this.db=db;this.flow=flow;}
    @Scheduled(fixedDelayString="${repair.sla.scan-ms:60000}",initialDelayString="${repair.sla.initial-ms:60000}")
    @Transactional
    public void scan() {
        long now = System.currentTimeMillis();
        var orders = db.rows("SELECT * FROM cr_orders WHERE status IN('pending','open','assigned','processing')"
                + " AND overdue=0 AND (due_at<=? OR (warned=0 AND created_at+(due_at-created_at)*0.8<=?)) FOR UPDATE",now,now);
        for (var order : orders) {
            flow.recordSlaAlert(order, now >= number(order.get("due_at")));
        }
    }
}
