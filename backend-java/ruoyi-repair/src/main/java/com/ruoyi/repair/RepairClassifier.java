package com.ruoyi.repair;

import java.net.URI;
import java.net.http.*;
import java.time.Duration;
import java.util.*;
import java.util.concurrent.Semaphore;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;
import static com.ruoyi.repair.RepairStore.*;

@Service
public class RepairClassifier {
    private final ObjectMapper json;
    private final Semaphore inFlight=new Semaphore(2);
    private final HttpClient http=HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(3)).build();
    @Value("${repair.vision.url:}") private String url;
    @Value("${repair.vision.key:}") private String key;
    @Value("${repair.vision.model:deepseek-flash}") private String model;
    @Value("${repair.vision.timeout-ms:10000}") private long timeout;
    private static final String[][] RULES={{"水电","漏水","水龙头","水管","马桶","下水","热水","淋浴","停水","没水","跳闸","断电","插座","漏电","停电","电路","堵"},{"照明","灯","照明","不亮","闪烁","开关"},{"门窗","门","窗","锁","合页","玻璃","纱窗","把手","钥匙"},{"家具","床","桌","椅","柜","抽屉","板凳","家具"},{"网络","网","wifi","wi-fi","路由","宽带","信号"},{"空调","空调","制冷","制热","遥控","滤网","风扇","外机"}};
    public RepairClassifier(ObjectMapper json){this.json=json;}
    public Map<String,Object> classify(Map<String,Object>b,List<MultipartFile> photos,boolean allowSubmitted){
        if(allowSubmitted&&RepairWorkflow.CATEGORIES.contains(text(b,"aiCategory"))&&!text(b,"aiConfidence").isEmpty()) {
            try{double c=Double.parseDouble(text(b,"aiConfidence"));if(Double.isFinite(c))return map("category",b.get("aiCategory"),"confidence",Math.max(0,Math.min(1,c)),"summary",RepairWorkflow.cut(text(b,"aiSummary"),240),"source","submitted","imageAnalyzed",Boolean.parseBoolean(text(b,"aiImageAnalyzed")));}catch(NumberFormatException ignored){}
        }
        String text=text(b,b.containsKey("description")?"description":"text");
        String cat="其他";double best=0;
        for(var rule:RULES){int n=0;for(int i=1;i<rule.length;i++)if(text.toLowerCase(Locale.ROOT).contains(rule[i]))n++;if(n>best){best=n;cat=rule[0];}}
        var fallback=map("category",cat,"confidence",best==0?.2:Math.min(.9,.45+best*.15),"source","keyword-rule","imageAnalyzed",false,"summary",text.isEmpty()?"未提供文字描述，待人工确认":RepairWorkflow.cut(text,160));
        if(photos.isEmpty()||url.isBlank()||key.isBlank()||!inFlight.tryAcquire())return fallback;
        try{
            List<Object> content=new ArrayList<>();content.add(map("type","text","text","请根据报修描述和现场照片进行初步分类。类别只能是："+String.join("、",RepairWorkflow.CATEGORIES)+"。仅返回 JSON：{\"category\":\"类别\",\"confidence\":0.8,\"summary\":\"80字以内的可见现象摘要\"}。不要编造照片不可见细节。描述："+RepairWorkflow.cut(text,500)));
            for(var f:photos)content.add(map("type","image_url","image_url",map("url","data:"+f.getContentType()+";base64,"+Base64.getEncoder().encodeToString(f.getBytes()),"detail","low")));
            String body=json.writeValueAsString(map("model",model,"temperature",0,"max_tokens",240,"thinking",map("type","disabled"),"response_format",map("type","json_object"),"messages",List.of(map("role","user","content",content))));
            var req=HttpRequest.newBuilder(URI.create(url)).timeout(Duration.ofMillis(Math.max(1000,Math.min(timeout,15000)))).header("Authorization","Bearer "+key).header("Content-Type","application/json").POST(HttpRequest.BodyPublishers.ofString(body)).build();
            var response=http.send(req,HttpResponse.BodyHandlers.ofString());
            if(response.statusCode()/100!=2)return fallback;
            String raw=json.readTree(response.body()).path("choices").path(0).path("message").path("content").asText();int a=raw.indexOf('{'),z=raw.lastIndexOf('}');if(a<0||z<a)return fallback;
            var result=json.readTree(raw.substring(a,z+1));String category=result.path("category").asText();if(!RepairWorkflow.CATEGORIES.contains(category))return fallback;
            double confidence=result.path("confidence").asDouble(.65);if(!Double.isFinite(confidence))confidence=.65;
            return map("category",category,"confidence",Math.max(0,Math.min(1,confidence)),"source","vision-model","imageAnalyzed",true,"summary",RepairWorkflow.cut(result.path("summary").asText("已完成照片初步分析，请核对现场情况"),240));
        }catch(Exception e){if(e instanceof InterruptedException)Thread.currentThread().interrupt();return fallback;}
        finally{inFlight.release();}
    }
}
