package com.ruoyi.repair;

public class RepairException extends RuntimeException {
    public final int status;
    public RepairException(int status, String message) { super(message); this.status = status; }
    public static void require(boolean ok, int status, String message) {
        if (!ok) throw new RepairException(status, message);
    }
}
