package com.ruoyi.repair;

import java.util.Map;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

@RestController @RequestMapping("/admin/data")
public class RepairDataController {
    private final RepairIdentity identity;private final RepairData data;
    public RepairDataController(RepairIdentity identity,RepairData data){this.identity=identity;this.data=data;}
    @GetMapping("/catalog") public Object catalog(){identity.current("admin");return data.catalog();}
    @GetMapping("/export/{name}") public Object export(@PathVariable String name){identity.current("admin");return data.list(name,"",200,0,true);}
    @GetMapping("/{name}") public Object list(@PathVariable String name,@RequestParam(defaultValue="")String q,@RequestParam(defaultValue="50")int limit,@RequestParam(defaultValue="0")int offset){identity.current("admin");return data.list(name,q,limit,offset,false);}
    @PostMapping("/{name}") public Object create(@PathVariable String name,@RequestBody Map<String,Object>b){return ResponseEntity.status(201).body(data.write(name,null,b,identity.current("admin")));}
    @PatchMapping("/{name}/{id}") public Object edit(@PathVariable String name,@PathVariable long id,@RequestBody Map<String,Object>b){return data.write(name,id,b,identity.current("admin"));}
    @DeleteMapping("/{name}/{id}") public Object delete(@PathVariable String name,@PathVariable long id){return data.delete(name,id,identity.current("admin"));}
}
