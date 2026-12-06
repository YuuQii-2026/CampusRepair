package com.ruoyi.repair;

import java.nio.file.Path;
import org.mybatis.spring.annotation.MapperScan;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableScheduling;
import org.springframework.web.servlet.config.annotation.*;

@Configuration
@EnableScheduling
@MapperScan("com.ruoyi.repair")
public class RepairConfig implements WebMvcConfigurer {
    @Value("${repair.webroot}") private String webroot;
    @Override public void addResourceHandlers(ResourceHandlerRegistry r){
        r.addResourceHandler("/**").addResourceLocations(Path.of(webroot).toAbsolutePath().toUri().toString());
    }
    @Override public void addViewControllers(ViewControllerRegistry r){r.addViewController("/").setViewName("forward:/index.html");r.addRedirectViewController("/admin-console/","/#/index");}
}
