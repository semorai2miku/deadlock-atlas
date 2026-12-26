# 客户端分层与扩展

应用运行在一个 Flutter 进程内。领域规则和本地用例用纯 Dart 编写，界面与数据源分别通过接口接入。角色关联保存在本机，无需自建账号服务。

## 从「我的角色」读起

1. [桌面入口](../lib/src/app/atlas_app.dart)注入数据接口、用户资料库和 Steam 识别函数。[关联弹窗](../lib/src/desk/profile.dart)只在用户要求识别时调用[平台通道](../lib/src/app/steam_account.dart)。[Windows 宿主](../windows/runner/flutter_window.cpp)只查询当前用户的 Steam 数字账号，缺失或异常时允许手动填写。
2. [PlayerId](../lib/src/atlas/matches.dart)将几种输入统一为 Steam 账号数字。确认后，[AtlasState](../lib/src/desk/state.dart)依次执行本地写入。保存成功才切换当前账号。关联、最近查询和本机出装共用 [LocalLibrary](../lib/src/atlas/library.dart) 的一份版本化记录。
3. [DeadlockApi](../lib/src/deadlock/api.dart)生成只读查询。[编解码器](../lib/src/deadlock/codec.dart)校验数据并减少落盘字段，例如只保留 Steam 公开昵称。[Query](../lib/src/deadlock/query.dart)从缓存发出快照，需要时再联网刷新。查询对象不持有 Flutter 组件。
4. [MatchHistory](../lib/src/atlas/matches.dart)负责排序、去重和确定最近 20 场。[Results](../lib/src/atlas/matches.dart)只对传入的样本计算胜率。角色页按近况或全部收录记录分组，不会为每个英雄单独请求历史。
5. [展示组件](../lib/src/desk/widgets.dart)只订阅当前资源。战绩和角色页共享该账号的刷新计数，查询其他人不会改动关联。清缓存使旧订阅和进行中的旧英雄请求失效，保留本机关联和出装。

## 组件画廊的外观设置

1. [画廊](../lib/src/gallery/gallery.dart)把外观值与回调交给调色带和设置行。选项变化时，组件返回一份新的不可变 `Appearance`。
2. [应用入口](../lib/src/app/luma_app.dart)把回调连接到 [AppearanceController](../lib/src/app/appearance_controller.dart)。控制器先更新界面，再按提交顺序保存。旧请求的失败不能覆盖较新的选择。
3. 控制器只知道 [AppearanceRepository](../lib/src/appearance/appearance.dart)。[LocalAppearance](../lib/src/appearance/local_appearance.dart)负责 `appearance.v1` 的序列化。遇到新版本字段或损坏值时按字段回退。
4. [DriftPreferences](../lib/src/storage/drift_stores.dart)把偏好写入应用支持目录内的 `luma.sqlite`。读取失败时可以重新加载，写入失败时可以再次保存当前值。
5. [providers.dart](../lib/src/app/providers.dart)统一持有连接并管理释放。画廊不订阅网络提供器，打开、切页和调整主题都不会访问外部数据源。

## 模块边界

| 模块 | 可以使用 | 需要隔离 |
| --- | --- | --- |
| `foundation` | Dart 值类型、契约、缓存协调和事务装饰器 | Flutter、Riverpod、HTTP 客户端和数据库类型 |
| `appearance` | 不可变配置、仓储契约和基于偏好接口的映射 | 界面颜色、数据库表、平台路径 |
| `atlas` | 玩家、英雄和出装模型，统计规则，偏好接口 | Flutter、网络、平台通道、数据库表 |
| `deadlock` | 公开资源查询、JSON 字段映射、领域模型 | 页面、真实 HTTP 客户端、Drift |
| `desk` | 界面状态、领域模型、查询、外观与通用组件 | 注册表、Dio、Drift 和依赖装配 |
| `network` | Dio、HTTPS 请求和响应头解析 | 页面、Drift 表和业务计算 |
| `storage` | Drift 表、事务、查询、文件数据库和内存执行器 | 网络请求和组件状态 |
| `ui` | Flutter、官方 `material_ui` 和本模块的视觉规范 | 业务、存储、网络和 Riverpod |
| `gallery` | 自有 UI、外观值与演示用的局部状态 | 实际数据库和网络客户端 |
| `app` | 平台目录、生命周期、用例与具体依赖装配 | 具体业务规则 |

[依赖检查](../test/architecture_test.dart)解析导入、条件导入和导出，覆盖公开入口与上表中除装配层之外的目录。增加新的模块时一起更新边界测试。

## 添加一个模块

先用当前功能的名字建目录。只需要一个值与一个读取接口时，可以先把它们放在一起。随着职责增加，再按下面的顺序拆开。

- **领域**保存值对象、实体和规则。跨对象的规则使用普通 Dart 类作为领域服务。依赖通过构造函数传入，无需继承框架基类。
- **应用**在用例中协调接口。一次写入用 `CommandHandler<C, R>` 表达。只读查询返回投影或 `Stream`，无需经过命令管道。
- **适配器**把 HTTP 响应和数据库行映射到用例需要的数据结构。给领域层的接口使用领域类型，避免暴露 `Response` 或生成的表类型。
- **展示**从应用层取得状态，把值和回调交给组件。文本编辑、折叠、临时选择只留在当前页面。
- **装配**在 `app` 中创建实现并注册销毁逻辑。测试通过 provider 覆盖或直接构造替身，避免依赖本机目录和真实网络。

需要原子提交时，用 `TransactionalHandler(unit, handler)` 组合本地写用例。`LumaDatabase` 实现了 `UnitOfWork`。完整示例见[事务回滚测试](../test/foundation/database_test.dart)。先完成网络等待和计算，再开本地事务。异常应传出事务边界以触发回滚。

## 本地数据与请求

`DriftPreferences` 保存长期偏好，`DriftDocuments` 保存可重新下载的公开 JSON。两者分表。缓存按最近校验时间保留，读取不更新排序字段。默认最多保留 512 条和 32 MiB 正文，可通过构造参数调小。SQLite 的空闲页可复用，数据库文件大小还包含索引与页面开销。

计量使用 [SQLite 的 octet_length](https://sqlite.org/lang_corefunc.html#octet_length) 读取列的字节长度。若自行替换原生 SQLite 库，需要支持该函数的版本。项目使用锁文件对应的原生构建。

| 行为 | 约定 |
| --- | --- |
| 本地订阅 | `watch` 只在正文变化时通知。`watchDocument` 额外提供校验时间、过期时间与 ETag。订阅不联网，展示时可用 `isFresh` 判断有效期 |
| 显式刷新 | 用例调用 `load`。同键并发调用共享一次请求，有效期内直接读本地。`force` 可以跳过有效期判断，仍遵守等待窗口 |
| 校验与落盘 | 公开 HTTPS 地址、完整查询串和语言组成键。处理 `max-age`、`Age`、ETag 和 304。正文先做 JSON 语法校验，业务字段仍须由模块检查 |
| 故障 | 临时故障只有在 `stale-if-error` 允许时才能作为刷新结果返回过期快照。429 和 503 的 `Retry-After` 在当前实例中按资源生效。明确的访问限制会清除该键 |
| 不可存储 | `no-store` 和不能安全区分的 `Vary` 不落库。超过总预算的单条正文也不保留。调用方可使用当次 `load` 返回的内容 |
| 清理 | `clear` 只清公开资源。清理前已启动的慢请求无法重新写入。偏好保持不变 |

缓存键包含请求地址，禁止把密钥、令牌或私密查询参数传给它。[缩略图客户端](../lib/src/network/thumbnail_client.dart)只允许指定资源域名和路径下的 WebP，每张最多 1 MiB，最多四个并发连接，和游戏 JSON 共用容量预算。仅玩家主动关联的 ID、最近查询、外观与本机出装写入偏好表。应用没有后台监听和自动同步账户的任务。

## 演进和验证

目前数据库版本为 1。修改现有表时提升 `schemaVersion`，提供从旧版开始的迁移并用旧库样本做重开测试。同步更新生成文件。不要以删除数据库代替升级。

可先读[角色与出装流程](../test/ui/atlas_test.dart)、[界面缩放测试](../test/ui/atlas_layout_test.dart)、[缓存测试](../test/foundation/resource_cache_test.dart)和[偏好测试](../test/app/appearance_test.dart)。HTTP 测试把脚本化响应交给真实 Dio 适配器，SQLite 测试包含内存库和关闭后重开的文件库。
