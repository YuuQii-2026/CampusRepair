# CampusRepair — 智慧校园报修管理系统

面向高校宿舍与教学楼场景构建的三角色闭环报修平台（**报修人 · 维修人员 · 管理员**），包含 **Flutter 移动端 App**、**RuoYi Vue 3 管理后台** 以及 **Java 17 / Spring Boot 3.5 正式服务端**，并集成 **DeepSeek 多图视觉故障初判与关键词降级容错**。

> **架构演进说明**：本仓库同时保留了**当前正式版 Java 后端 (`backend-java/`)** 与**早期原型版 Node.js 后端 (`backend/`)**，二者对外暴露完全一致的移动端业务 API 契约，便于对照查看项目从原型期（Node.js + SQLite）无感平滑迁移至生产架构（Java 17 + Spring Boot 3.5 + MySQL 8 + Redis）的完整演进过程。

## 目录结构（双后端明确标注）

```text
CampusRepair/
├── backend-java/          # 【当前正式版 / 推荐使用】Java 17 + Spring Boot 3.5.16 + RuoYi 3.9.2
│   ├── ruoyi-repair/      #   核心校园报修业务模块（工单状态机、409 防冲突抢单、AI 视觉分类、SLA 超时调度）
│   ├── ruoyi-admin/       #   Spring Boot 启动入口与系统配置
│   ├── ruoyi-ui/          #   Vue 3 + Element Plus + ECharts 管理端前端
│   ├── sql/               #   初始化脚本（顺序：ry_20260417.sql -> quartz.sql -> campus-repair.sql）
│   └── .env.example       #   视觉接口与 SLA 配置示例
├── backend/               # 【早期 v1 原型版 / 历史归档】Node.js + Express + SQLite
│   ├── src/               #   原型期后端源码（不含本地 SQLite 数据文件与上传照片）
│   ├── public/admin/      #   早期轻量管理页
│   ├── test/              #   原型期 API 自动化测试
│   └── .env.example       #   原型环境变量示例
├── app/                   # 【Flutter 移动端（三角色统一客户端）】
│   ├── lib/               #   报修人提单/语音/拍照/AI 初判、维修工抢单/GPS 签到/耗材、管理员统计看板
│   └── android/           #   Android 工程（含 key.properties.example 签名配置模板）
└── docs/                  # 技术设计文档（接口文档.md、流程图.md、表结构.md）
```

## 核心功能亮点

- **三角色闭环状态机**：完整覆盖 `open -> assigned -> processing -> done -> reviewed` 工单流转、超时预警（`@Scheduled` 定时扫描）、催单记录与完工评价。
- **并发防冲突抢单**：维修工单广场优先展示紧急与临期工单，并发抢单采用事务/状态校验，冲突返回 HTTP `409 Conflict` 杜绝重复接单。
- **AI 视觉故障初判与容错降级**：`/meta/classify` 支持将最多 3 张现场故障照片提交给 DeepSeek 视觉接口输出限定分类、置信度与摘要；当未配置 Key 或外部接口超时时自动无缝降级为关键词规则引擎。
- **全链路工程校验**：从 Node.js + SQLite 迁移至 Spring Boot + MySQL InnoDB + Redis + JWT 全程保持 Flutter 客户端零改动兼容。

## 快速开始

### 方案 A：运行当前正式版（`backend-java/`，推荐）

1. **准备环境**：JDK 17、Maven 3.9+、Node.js 18+、MySQL 8.0、Redis。
2. **初始化数据库**：创建空库后按顺序导入：
   - `backend-java/sql/ry_20260417.sql`
   - `backend-java/sql/quartz.sql`
   - `backend-java/sql/campus-repair.sql`
3. **配置数据源与密钥**：
   - 复制 `backend-java/.env.example` 为 `backend-java/.env`（按需填写 `VISION_API_KEY`）；
   - 按实际环境修改 `backend-java/ruoyi-admin/src/main/resources/application.yml` 与 `application-druid.yml` 中的 MySQL、Redis 及 `token.secret`（生产环境请勿使用默认口令）。
4. **启动后端与 Vue 3 管理后台**：
   ```bash
   # 启动 Java 后端
   cd backend-java
   mvn -pl ruoyi-admin -am -DskipTests package
   java -jar ruoyi-admin/target/ruoyi-admin.jar

   # 启动 Vue 3 管理后台（开发模式）
   cd backend-java/ruoyi-ui
   npm install
   npm run dev
   ```

### 方案 B：运行早期原型版（`backend/`，仅作轻量体验或迁移对照）

```bash
cd backend
cp .env.example .env
npm install
npm start
```

### 编译 Flutter 移动端（`app/`）

```bash
cd app
flutter pub get
# 如需正式签名打包，请先参考 app/android/key.properties.example 配置 app/android/key.properties
flutter build apk --debug
```

## 文档

- [接口文档](docs/接口文档.md)
- [业务流程图](docs/流程图.md)
- [数据库表结构](docs/表结构.md)

## 开源许可

本项目采用 [MIT License](LICENSE) 开源；`backend-java/` 基于 RuoYi-Vue / RuoYi-Vue3（MIT License）二次开发。