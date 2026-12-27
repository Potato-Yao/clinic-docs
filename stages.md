Ran list repos and clinic-backend tags
Ran check sibling repos and clinic-backend log
Ran list /Projects/clinic and check tags
Ran read full clinic-backend git log
Analyzed output.txt:L1-357
Ran inspect clinic_django and message-gateway
Ran inspect clinic_django models and routes
Ran inspect clinic-backend structure across tags
Ran check pre-v0.1.0 layout, compose services, sibling repos
Ran inspect prod compose, CI, database, and notification modules
Ran check replica files, multimeter, and early tagger

> 注：当前工作区 [clinic30/clinic-backend](file:///home/potato/Projects/clinic30/clinic-backend) 为浅克隆（shallow clone，仅保留最近 16 条提交），因此以下分析结合了完整仓库 [clinic/clinic-backend](file:///home/potato/Projects/clinic/clinic-backend) 的全部 **343 次提交**与 **v0.0.1-alpha ~ v0.6.5** 所有 Tag（两者 `HEAD` 一致，均为 `0645bc4`），并对照了旧版后端 [clinic_django](file:///home/potato/Projects/clinic/clinic_django) 以及配套项目 [message-gateway](file:///home/potato/Projects/clinic/message-gateway)、[clinic-health-monitor](file:///home/potato/Projects/clinic/clinic-health-monitor)、[multimeter](file:///home/potato/Projects/clinic/multimeter) 等。

---

## 一、总体架构演进脉络

`clinic-backend` 从 **2026-07-09** 初始化到 **2026-12-17**，在五个多月内完成了从“Django 业务复刻”到“高可用、多校区、AI 内置、可观测、动态配置驱动的分布式诊所后端”的演进：

| 阶段 | 时间 | 版本范围 | 核心架构形态与定位 |
|---|---|---|---|
| **1. 复刻与基建** | 07-09 ~ 09-19 | Pre-`v0.0.1` | Go (Gin + GORM) 分层单体，复刻 `clinic_django` 全部功能 + 兼容旧接口 + Docker/CI + 外部 HTTP Tagger |
| **2. 状态与安全增强** | 09-22 ~ 10-19 | `v0.0.1-alpha` ~ `v0.0.5` | 引入 Redis（同步计数器、操作快照撤回滑动窗口）、冲突检查、液金（Liquid Metal）风险识别 |
| **3. 模块化与存储** | 10-19 ~ 10-29 | `v0.1.0` ~ `v0.1.6` | 按领域重组 `internal/` 模块化单体；引入 RustFS (S3) 实现工单图片存储与预签名直传 |
| **4. AI 内置与消息解耦** | 11-02 ~ 11-14 | `v0.2` ~ `v0.2.4` | 用 `cloudwego/eino` 内置 Agent 取代外部 Tagger 服务；消息发送从直连 NapCat 抽离为独立 `message-gateway`；引入健康监控与持久化提醒任务 |
| **5. 多校区与去 ORM** | 11-14 ~ 11-18 | `v0.3.0` ~ `v0.4.0` | 引入多校区（Campus）与诊室分配策略；全面用原生 SQL 替换 GORM 业务查询，解决性能与并发问题 |
| **6. 企业治理与通知体系** | 11-18 ~ 11-29 | `v0.5.0` ~ `v0.5.12` | Realm 权限体系、钉钉消息中心集成、数据库动态配置中心、Append-only 审计日志、爽约封禁、压测工具分发 |
| **7. 高可用与可观测性** | 11-29 ~ 12-17 | `v0.6.0` ~ `HEAD` | LLM 模型池与健康检查平滑切换、PostgreSQL→SQLite 故障转移与持久化复制日志、基础设施定时探活、钉钉 Outbox 与状态追踪、Forgejo Dev CI/CD |

---

## 二、分版本详细演进过程

### 阶段 1：复刻旧版 `clinic_django` 与基础工程化（2026-07-09 ~ 2026-09-19）

旧版 [clinic_django](file:///home/potato/Projects/clinic/clinic_django) 是一个经典的 Django + DRF 单体应用，核心模型为 `ClinicUser`、`Record`、`Date`、`Announcement`、`Campus`，对外提供 `/api/users`、`/api/records`、`/api/wechat`、`/api/date`、`/api/announcement`、`/api/campus`。

- **初始分层单体（07-09 ~ 07-23）**：
  - 使用 Go + Gin + GORM（支持 PostgreSQL / SQLite），早期目录为经典的水平分层：`handlers/`、`models/`、`services/`、`cmd/`、`fake/`、`tests/`。
  - 逐一复刻了旧版的公告、服务日期、诊室、工单（Ticket/Record）、用户、CAS 认证与角色鉴权（含本地 Fake CAS 和数据库 Seed 脚本）。
  - 做了**旧版 API 适配层**（`1830361`、`80e52e8`，包括 `/wechat` 时区偏移兼容等），保证平滑替换旧后端。
  - 在复刻之外补齐了新业务能力：**排班表**（`clinic_work_schedule` CRUD）、服务日容量缩减、跨午夜自动更新工单状态等。
- **容器化、PostgreSQL 适配与 CI（08-25 ~ 09-02）**：
  - 新增 `docker-compose.yml` 与北理工网协服务器专用 `docker-compose.prod.yml`（此时仅 `db` + `backend`），并配置了 GitHub Actions 自动构建发布 Docker 镜像（`48f733e`，后于 `5411090` 改为仅推送 Tag 时触发）。
  - 修复大量 PostgreSQL 兼容性问题（如 `"user"` 关键字加引号、公告字段转 `snake_case`、`PreferSimpleProtocol`）。
  - 员工模型将手机号替换为邮箱，增加 `clinic_staff` 版本号用于强制重新登录（`8872704`）。
- **提前接单（09-04）**：在预约日期前接单时，释放原预约日的名额（`9f59cdb`）。
- **初代 AI 自动贴标（09-13 ~ 09-19）**：
  - 引入工单标签（`record_tag`）及内置标签目录 SQL。
  - 此时 AI 贴标采用**外部 HTTP Tagger 服务**模式（`handlers/tagger_client.go` + `services/tagger_service.go`），后端启动时检查连通性并通过 HTTP 调用外部服务。

---

### 阶段 2：`v0.0.1-alpha` ~ `v0.0.5` —— 引入 Redis、防误操作与液金检测（2026-09-22 ~ 2026-10-19）

- **`v0.0.1-alpha`（09-24）**：引入 **Redis**，实现按分组（per-group）的数据变更计数器（sync counter），供前端轻量轮询感知数据变化。
- **`v0.0.1-rc1` / `v0.0.2`（09-24）**：将 Redis 封装为自包含服务；实现**工单操作快照与撤回（Action Snapshot & Revert）**，基于 Redis 滑动窗口（`RECORD_ACTION_WINDOW`）支持一定时间内的操作撤销。
- **`v0.0.3` ~ `v0.0.4`（10-12 ~ 10-13）**：新增非冲突工单检查器（保护诊室修改接口），优化管理端记录查询与 `ErrRecordNotFound` 日志静默。
- **`v0.0.5`（10-19）**：引入**液金笔记本（Liquid Metal）风险识别**能力（针对使用液金散热的机型，拆机清理存在短路风险）。基于通用 Tagger 服务，在工单插入时自动异步检测，将疑似机型标记为 `liquid_metal_to_verify`，并在管理端展示状态。

---

### 阶段 3：`v0.1.0` ~ `v0.1.6` —— 模块化大重构与 S3 对象存储（2026-10-19 ~ 2026-10-29）

- **`v0.1.0`（10-19）**：**里程碑式重构**（`d82d9a4`: *"reorganize the backend by module, really great change"*）。
  - 彻底告别水平分层（`handlers/models/services`），转为**按业务领域垂直切分的 `internal/` 模块化单体**：`announcement`、`app`、`auth`、`calendar`、`changes`、`database`、`httpx`、`legacy`、`record`、`room`、`scheduling`、`staff`、`tagging`、`testutil`。
  - 同时新增 sync 轮询间隔接口。
- **`v0.1.1` ~ `v0.1.3`（10-20 ~ 10-22）**：公告新增 `enabled` 开关；新增本地一键开发脚本 `dev.sh`；取消硬编码液金标签；支持按 `realname` 查询工单；统一测试目录与 `API.md` 文档规范。
- **`v0.1.4`（10-26）**：引入 **RustFS**（S3 兼容对象存储）和 `aws-sdk-go-v2`，新增 `internal/storage`，实现基础 S3 操作与 **Presigned GET/PUT 预签名 URL**，启动时强校验 S3 可用性。
- **`v0.1.5` ~ `v0.1.6`（10-27 ~ 10-29）**：基于 S3 落地**工单照片（Record Photo）**全链路：上传、数量统计、排序（reorder）、删除工单时级联清理 S3 对象；查询响应补充 `worker_realname`。

---

### 阶段 4：`v0.2` ~ `v0.2.4` —— Eino 内置 AI Agent 与 `message-gateway` 解耦（2026-11-02 ~ 2026-11-14）

- **`v0.2` / `v0.2.0-rc1`（11-02 ~ 11-03）**：**AI 架构收口**。
  - 引入字节开源的 `github.com/cloudwego/eino`，新增 `internal/agent` 模块，实现内置 Tagger Agent 与 Agent Pool，并增加 Provider 连通性检测。
  - 彻底移除旧的外部 HTTP Tagger 服务（`10c9a4c`），减少部署组件与网络跳转。
- **`v0.2.1`（11-03 ~ 11-04）**：**初探 QQ 消息推送**。
  - 在 `clinic-backend` 内部新建 `internal/message`（消息队列、发送间隔控制 gap、Sender 接口、NapCat 实现），并在 `docker-compose.yml` 中直接编排 `napcat`。
- **`v0.2.2`（11-05）**：**消息层迅速服务化拆分为独立仓库 [message-gateway](file:///home/potato/Projects/clinic/message-gateway)**。
  - 对比 `message-gateway` 的 git log 可见，它在 11-05 同步立项，迅速迭代出 `v0.0.1`（Fake NapCat）→ `v0.0.2`（WebSocket Hub + 观察队列）→ `v0.0.3`（消息状态可查询）→ `v0.0.4`（多账号支持）→ `v0.0.5`（OneBot 账号模型、反向代理与 `client_token` 鉴权）→ `v0.0.6`（账号级排队发送，移除旧接口）→ `v0.0.7`（上游事件流）。
  - `clinic-backend` 从直连 NapCat 改为通过 `message-gateway` 发消息。
- **`v0.2.3`（11-10）**：为员工增加 QQ 号字段。
  - 本地开发集成 Fake NapCat（`082d098`）。
  - 在 `docker-compose.prod.yml` 中加入独立的 [clinic-health-monitor](file:///home/potato/Projects/clinic/clinic-health-monitor)（监听后端 `/healthz` 和管理端前端 `/`，异常时经由 `message-gateway` 告警）。
- **`v0.2.4`（11-12 ~ 11-14）**：基于 `message-gateway` 落地**持久化服务日提醒系统（Service Date Reminders）**——包含提醒配置、时间窗口发现、持久化任务表、租约恢复（lease recovery）、重试与积压处理。

---

### 阶段 5：`v0.3.0` ~ `v0.4.0` —— 多校区模型与策略、业务查询迁移至原生 SQL（2026-11-14 ~ 2026-11-18）

- **`v0.3.0`（11-14）**：合并 `dev-campus`，引入多校区模型（Campus），为 `room` 增加 `campus` 外键和 `type` 字段。
- **`v0.3.1` ~ `v0.3.3`（11-16 ~ 11-18）**：
  - 上线面向客户端的校区/诊室列表 API、校区级诊室分配策略（Room Selection Policies）、管理端按校区筛选工单、移除旧的自动选室类型，以及已到场工单跨午夜自动完成逻辑。
- **`v0.4.0`（11-14 ~ 11-18，合并 `dev-sql`）**：**业务查询改用原生 SQL**，数据库初始化和迁移仍使用 GORM。
  - 将 `announcement`、`auth session`、`room`、`staff`、`scheduling`、`tagging`、`record` 等全部核心服务的 ORM 逻辑逐一替换为**原生 SQL**（`3c6087c` ~ `34c98c4`）。
  - 同步做了批量预约计数查询以消除 N+1、修复旧库可空字段扫描、修复并发工单操作与撤回的竞态条件、修复定时清理误覆盖完成时间等问题。

---

### 阶段 6：`v0.5.0` ~ `v0.5.12` —— 企业级治理：权限、钉钉、动态配置中心与审计日志（2026-11-18 ~ 2026-11-29）

这一阶段功能密度极高，系统从“业务可用”走向“可运营、可审计、可热配”：

- **`v0.5.0`（11-18）**：引入基于 Realm 的 Superadmin 鉴权，将测试代码统一整理至 `tests/`。
- **`v0.5.0-rc1`（11-18）**：在 CAS 登录时应用 Realm 角色映射。
- **`v0.5.0-rc2`（11-19）**：将 `clinic maintainer` 映射为超管角色。
- **`v0.5.1` ~ `v0.5.3`（11-20 ~ 11-22）**：
  - **数据库动态配置中心（`internal/config`）**：将大量原本写死在环境变量中的运行时配置迁移到数据库配置表，支持配置分组/元数据展示、只写敏感项（如 Tagger API Key）、作用域权限（Tagger/Gateway 仅超管可见）、运行时快照热生效（Tagger Worker 动态扩缩容、轮询间隔、员工版本号、消息网关与提醒配置），以及配置变更 sync 计数器。
  - `v0.5.2` 将 sync 端点设为公开；`v0.5.3` 为本地 Fake CAS 增加多角色账号切换。
- **`v0.5.4`（11-22）**：
  - **钉钉消息中心集成**：新增 `internal/notification` 客户端及本地 Fake 钉钉消息中心，支持工单预约/转交验证后的钉钉通知与班前提醒 Worker（可开关、可配模板）。
  - 钉钉通知支持接单时选定确认诊室、诊室变更时发送转交消息、接收人覆盖（用于测试/调试）以及钉钉配置项全面接入动态配置中心。
- **`v0.5.5` ~ `v0.5.6`（11-22 ~ 11-23）**：
  - **Append-only 审计日志（`internal/journal`）**：新增只追加日志存储与管理端查询 API，完整记录工单操作与撤回、配置修改（含密钥脱敏）、提醒与即时通知的投递生命周期及钉钉消息 ID，并接入 journal sync counter。
  - `v0.5.6` 将 Redis 状态从 `/healthz` 移除（避免 Redis 抖动导致整个后端被误判不健康）。
- **`v0.5.7` ~ `v0.5.9`、`v0.5.12`（11-26 ~ 11-29）**：新增 `internal/multimeter` 模块，通过后端提供压测/基准测试客户端 [multimeter](file:///home/potato/Projects/clinic/multimeter)（及 Windows 所需的 `dxcompiler.dll`）的校验与签名下载接口。
- **`v0.5.10`（11-28）**：**用户爽约封禁体系（User Ticket Ban）**——支持按校区配置爽约自动封禁策略、工单创建时强制校验并返回封禁原因、区分封禁/非封禁通知模板，且策略变更写入审计日志。
- **`v0.5.11`（11-28）**：新增服务完成提醒（Completion Reminder）机制。

---

### 阶段 7：`v0.6.0` ~ `v0.6.5` 及最新演进 —— 模型池、数据库容灾与可观测性（2026-11-29 ~ 2026-12-17）

- **`v0.6.0`（11-29）**：**LLM 模型池（`internal/llm`）**。
  - 彻底取代单一 Tagger 模型配置：支持多模型持久化存储、管理端 CRUD API、Agent 对话模型支持 `reasoning_effort`、定时健康检查与策略平滑切换（gradual policy switching）、持久化最近检查时间，并将旧 Tagger 配置自动迁移进模型池。
- **`v0.6.1`（11-30）**：**数据库高可用容灾（PostgreSQL → 本地 SQLite 故障转移）与基础设施状态面板**。
  - 在 `internal/database/replica/` 实现了 `capture` / `driver` / `manager` / `replay` / `snapshot`：**持久化复制日志（durable replication journal）+ 本地 SQLite 备份与自动 Failover**。当主库 PostgreSQL 不可用时可切换本地 SQLite，恢复后重放日志、重载运行时状态并处理不确定提交与照片恢复（`docker-compose.yml` 同步增加 `backenddata` 卷并升级 `pgdata18`）。
  - 新增管理端与机器可读的基础设施状态端点（infrastructure status）。
- **`v0.6.2`（12-01）**：基础设施探活改为后端按可配置间隔主动执行，模型池检查同样收敛到后端定时任务，并新增 `model` 与 `infrastructure` 两个 sync 同步组。
- **`v0.6.3` ~ `v0.6.4`（12-01）**：
  - 停用钉钉班前提醒 Worker，改为**持久化钉钉状态通知 Outbox**（发件箱模式），确保工单状态变更通知可靠投递。
  - 新增用户封禁状态查询端点（`v0.6.4`）。
- **`v0.6.5`（12-07）**：优化多校区均衡选室算法，改为按工单速率（ticket rate）均衡分配。
- **v0.6.5 之后 ~ `HEAD`（12-17）**：
  - **Forgejo Dev CI/CD**：新增 `.forgejo/workflows/dev-cd.yml`（预置 Go 工具链，接入自建 prod runner），形成 GitHub Release + Forgejo Dev 双轨 CI/CD。
  - **钉钉发送链路可观测性与手动干预**：在运行时持续追踪钉钉 Token 获取与消息发送尝试，暴露钉钉发送状态查询接口与**手动强制刷新 Token** 接口；优化异步队列投递判定（提交 5 秒后检查一次送达状态，修复入队后过早判定失败的问题）；微调天选笔记本液金提示词。

---

## 三、配套项目与整体生态对照

把 `clinic-backend` 放到整个 `clinic` 生态中看，职责边界非常清晰：

1. **[clinic_django](file:///home/potato/Projects/clinic/clinic_django)（旧版后端）**：奠定了核心领域模型（User/Record/Date/Announcement/Campus）与早期微信/管理端接口契约；`clinic-backend` 早期通过 `internal/legacy` 完整承接并最终替代了它。
2. **[message-gateway](file:///home/potato/Projects/clinic/message-gateway)（独立 QQ/OneBot 消息网关）**：从 `clinic-backend` `v0.2.1` 的内嵌 NapCat 客户端独立拆分（`v0.2.2`），专门负责多账号管理、OneBot 反向代理、发送限流排队、WebSocket 事件流与消息状态追踪，让 `clinic-backend` 和 `clinic-health-monitor` 都能复用同一套可靠消息通道。
3. **[clinic-health-monitor](file:///home/potato/Projects/clinic/clinic-health-monitor)（独立健康监控）**：在 `v0.2.2` 之后加入生产编排，独立监控后端 `/healthz` 与管理端前端，通过 `message-gateway` 告警，避免“被监控者宕机后无法自报故障”。
4. **[multimeter](file:///home/potato/Projects/clinic/multimeter)（Rust 压测/测试工具）**：在 `v0.5.7`~`v0.5.12` 由后端托管其可执行文件及 `dxcompiler.dll` 的校验与签名下载。
5. **[clinic_proxy_dingtalk](file:///home/potato/Projects/clinic/clinic_proxy_dingtalk)**：早期 i北理钉钉代理服务；在 `v0.5.4`~`v0.6.3` 中，`clinic-backend` 进一步直接集成了钉钉消息中心与 Outbox 投递机制，补全了面向用户的多端触达闭环。