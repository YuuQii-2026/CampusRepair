package com.ruoyi.repair;

import java.util.Map;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.multipart.MaxUploadSizeExceededException;

@Order(Ordered.HIGHEST_PRECEDENCE)
@RestControllerAdvice(basePackages = "com.ruoyi.repair")
public class RepairErrors {
    @ExceptionHandler(RepairException.class)
    public ResponseEntity<?> business(RepairException e) { return ResponseEntity.status(e.status).body(Map.of("error", e.getMessage(), "msg", e.getMessage(), "code", e.status)); }
    @ExceptionHandler(DataIntegrityViolationException.class)
    public ResponseEntity<?> integrity(DataIntegrityViolationException e) { return ResponseEntity.status(409).body(Map.of("error", "记录重复或关联数据不符合约束", "msg", "记录重复或关联数据不符合约束", "code", 409)); }
    @ExceptionHandler({IllegalArgumentException.class, org.springframework.http.converter.HttpMessageNotReadableException.class})
    public ResponseEntity<?> invalid(Exception e) { return ResponseEntity.badRequest().body(Map.of("error", "请求字段格式不正确", "code", 400)); }
    @ExceptionHandler(MaxUploadSizeExceededException.class)
    public ResponseEntity<?> upload(Exception e) { return ResponseEntity.status(413).body(Map.of("error", "单张照片不能超过 8MB，每次最多 3 张", "code", 413)); }
}
