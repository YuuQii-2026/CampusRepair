package com.ruoyi.repair;

import java.io.*;
import java.nio.file.*;
import java.util.*;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.core.io.FileSystemResource;
import org.springframework.core.io.Resource;
import org.springframework.http.MediaType;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;
import org.springframework.web.multipart.MultipartFile;
import static com.ruoyi.repair.RepairException.require;

@Service
public class RepairFiles {
    private final Path root;
    public RepairFiles(@Value("${repair.uploads}") String path) { root=Path.of(path).toAbsolutePath().normalize(); }
    public void validate(List<MultipartFile> files) throws IOException {
        require(files.size()<=3,400,"每次最多上传 3 张照片");
        for (var f:files) {
            require(!f.isEmpty()&&f.getSize()<=8*1024*1024,400,"照片为空或大于 8MB");
            require(Set.of("image/jpeg","image/png","image/webp").contains(f.getContentType()),400,"仅支持 JPG、PNG、WEBP 照片");
            try (var in=f.getInputStream()) {
                byte[] h=in.readNBytes(12);
                boolean jpg=h.length>=3&&(h[0]&255)==255&&(h[1]&255)==216&&(h[2]&255)==255;
                boolean png=h.length>=8&&(h[0]&255)==137&&h[1]==80&&h[2]==78&&h[3]==71&&h[4]==13&&h[5]==10&&h[6]==26&&h[7]==10;
                boolean webp=h.length>=12&&new String(h,0,4,java.nio.charset.StandardCharsets.US_ASCII).equals("RIFF")&&new String(h,8,4,java.nio.charset.StandardCharsets.US_ASCII).equals("WEBP");
                require((jpg&&f.getContentType().equals("image/jpeg"))||(png&&f.getContentType().equals("image/png"))||(webp&&f.getContentType().equals("image/webp")),400,"图片内容和类型不匹配");
            }
        }
    }
    public static void requirePhotoName(String name) {
        require(name.matches("[A-Za-z0-9_-]+\\.(?i:jpe?g|png|webp)"),404,"照片不存在");
    }
    public Resource read(String name) {
        requirePhotoName(name);
        Path path = root.resolve(name);
        require(Files.isRegularFile(path, LinkOption.NOFOLLOW_LINKS),404,"照片不存在");
        return new FileSystemResource(path);
    }
    public MediaType mediaType(String name) {
        String extension = name.substring(name.lastIndexOf('.') + 1).toLowerCase(Locale.ROOT);
        return switch (extension) {
            case "png" -> MediaType.IMAGE_PNG;
            case "webp" -> MediaType.parseMediaType("image/webp");
            default -> MediaType.IMAGE_JPEG;
        };
    }
    public String save(MultipartFile file) throws IOException {
        Files.createDirectories(root);
        String suffix=switch(file.getContentType()){case "image/png"->".png";case "image/webp"->".webp";default->".jpg";};
        String name=UUID.randomUUID()+suffix; Path p=root.resolve(name);
        try (var input=file.getInputStream()) { Files.copy(input,p); } catch(IOException e){Files.deleteIfExists(p);throw e;}
        if(TransactionSynchronizationManager.isSynchronizationActive()) TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization(){
            @Override public void afterCompletion(int status){if(status!=STATUS_COMMITTED)try{Files.deleteIfExists(p);}catch(IOException ignored){}}
        });
        return name;
    }
}
