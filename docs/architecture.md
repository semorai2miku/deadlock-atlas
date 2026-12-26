# 客户端分层与扩展

应用运行在一个 Flutter 进程内。领域规则和本地用例用纯 Dart 编写，界面与数据源分别通过接口接入。角色关联保存在本机，无需自建账号服务。

## 从「我的」读起

1. [桌面入口](../lib/src/app/atlas_app.dart)注入数据接口、用户资料库和 Steam 识别函数。[关联弹窗](../lib/src/desk/profile.dart)只在用户要求识别时调用[平台通道](../lib/src/app/steam_account.dart)。[Windows 宿主](../windows/runner/flutter_window.cpp)只查询当前用户的 Steam 数字账号，缺失或异常时允许手动填写。
2. [PlayerId](../lib/src/atlas/matches.dart)将几种输入统一为 Steam 账号数字。确认后，[AtlasState](../lib/src/desk/state.dart)依次执行本地写入。保存成功才切换当前账号。关联、最近查询、首页布局和本机出装共用 [LocalLibrary](../lib/src/atlas/library.dart) 的一份版本化记录。
3. [DeadlockApi](../lib/src/deadlock/api.dart)生成只读查询。[编解码器](../lib/src/deadlock/codec.dart)校验数据并减少落盘字段，例如玩家资料只保留显示用的 ID、昵称和经校验的 Steam 头像地址。[Query](../lib/src/deadlock/query.dart)从缓存发出快照，需要时再联网刷新。查询对象不持有 Flutter 组件。
4. [MatchHistory](../lib/src/atlas/matches.dart)负责排序、去重和确定最近 20 场。[Results](../lib/src/atlas/matches.dart)只对传入的样本计算胜率。「我的」常用英雄默认按全部收录记录分组，可切换到近 20 场，不会为每个英雄单独请求历史。
5. [展示组件](../lib/src/desk/widgets.dart)只订阅当前资源。「我的」和「搜索」共用 [BattleHistory](../lib/src/desk/battle_history.dart) 和按账号隔离的刷新计数，查询其他人不会改动关联。清缓存使旧订阅和进行中的旧英雄请求失效，保留本机关联和出装。

## 从同一份数据构建多个视图

| 场景 | 入口与数据流 |
| --- | --- |
| 导航 | [AtlasShell](../lib/src/desk/shell.dart) 按需挂载，切页只发出导航通知。[LumaRetainedPage](../lib/src/ui/responsive.dart) 让不可见的页面停用焦点和动画，并沿用上次布局尺寸 |
| 首页 | [布局模型](../lib/src/atlas/dashboard.dart) 保存模块标识、顺序与宽度。[编辑器](../lib/src/desk/dashboard_editor.dart)在草稿中预览磁吸落位，保存后生效。首页直接复用玩家头部、排名行、更新条目与查询 |
| 战绩与单局 | [BattleLog](../lib/src/atlas/battle_log.dart) 先对已去重的记录筛选再分页。[MatchReport](../lib/src/atlas/reports.dart) 根据队伍和采样时刻计算总量。[MatchDetails](../lib/src/desk/report_page.dart) 在比赛号、首页和玩家详情间复用 |
| 版本与段位 | [PatchPeriod 和 RankSpan](../lib/src/atlas/meta.dart) 决定开局时间与段位闭区间。相同的 MetaQuery 生成英雄、装备统计两组参数，避免分母错配。默认跟随最新公告，手选版本与段位保留到本次退出 |
| 图鉴与装备 | [素材映射](../lib/src/deadlock/catalog_codec.dart) 和 [属性转换](../lib/src/deadlock/item_properties.dart) 解析中文素材。图鉴、实战装备、社区出装、统计面板共享同一份 ItemCatalog。对局内的技能与物品使用 [Loadout](../lib/src/atlas/loadout.dart) 区分 |
| 公告 | [JournalController](../lib/src/desk/journal_controller.dart) 负责启动检查和补齐中文正文。[UpdateFeed](../lib/src/deadlock/update_feed.dart) 校验来源和文章编号。[Journal](../lib/src/atlas/updates.dart) 决定版本次序、同步条件和译文配对 |

对局列表的附加战斗指标随当前页批量查询。快速翻页期间会取消尚未发出的查询。详情页一次读取整场数据，并批量补充公开昵称。时间线只使用事件时间、目标与参与者，缓存不保存地图坐标。原始素材在入库前裁减，较大的 JSON 交给独立的 Dart isolate 解析。图鉴按响应正文复用最近一次解析结果，清缓存时释放对应引用。

## 公告归档

启动时从 SQLite 还原官方公告、中文目录和已下载的纯文本。首次升级会尝试导入上一版的日志缓存。后台检查按进程合并，同一应用内的首页、更新和数据页共用归档。每次检查以官方公告为准。以原文链接为键，只写入新增和变化的条目，远端列表翻页不删除旧记录，摘要更新不会覆盖正文。

本机最新已存中文文章的发布时间落后于官方时，才同步中文目录和最新正文。如果目录已到、正文未到，下次只补正文。优先用正文或摘要中明确标出的北京时间精确到分钟配对。早期专栏若未标出时间，要求双方标题中都有唯一且相同的版本日期，且中文稿在官方公告后 48 小时内、下次公告前发布。存在冲突就独立列出。历史正文按篇打开或手动批量保存，按链接合并并发请求。遇到 B 站的 `-509` 时该类请求暂停五分钟，批量任务也会停止。保留本地已下载部分，不写入禁止保存的响应。

[阅读器](../lib/src/desk/update_reader.dart)按段落惰性构建视图。[段落解析](../lib/src/atlas/update_text.dart)在显示时提取小标题、项目符号和英雄标签，归档保留原始纯文本。公告和偏好都独立于可清理的网络缓存。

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
| `atlas_storage` | [DriftJournal](../lib/src/atlas_storage/update_journal.dart) 只在公告模型和数据库行之间转换，批量存入 SQLite | 网络请求、UI 和加载策略 |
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

缓存键包含请求地址，禁止把密钥、令牌或私密查询参数传给它。[缩略图客户端](../lib/src/network/thumbnail_client.dart)只读取指定域名、格式和路径下的 WebP 徽章、素材与 Steam 中等尺寸 JPEG 头像，Windows 下头像优先使用系统 WinHTTP，和游戏 JSON 共用容量预算。玩家关联、最近查询、首页布局、外观与本机出装写入偏好表。昵称候选列表仅用于当次查询。应用没有后台监听和自动同步账户的任务。

## 演进和验证

目前数据库版本为 2。从第 1 版升级只新增公告归档表，保留偏好和缓存。参见[归档和迁移测试](../test/atlas/journal_test.dart)。修改现有表时提升 `schemaVersion`，提供从旧版开始的迁移并用旧库样本做重开测试。同步更新生成文件。不要以删除数据库代替升级。

可先读[版本和段位筛选测试](../test/ui/dashboard_test.dart)、[对局详情测试](../test/ui/report_test.dart)、[角色与出装流程](../test/ui/atlas_test.dart)、[界面缩放测试](../test/ui/atlas_layout_test.dart)、[缓存测试](../test/foundation/resource_cache_test.dart)和[偏好测试](../test/app/appearance_test.dart)。HTTP 测试把脚本化响应交给真实 Dio 适配器，SQLite 测试包含内存库和关闭后重开的文件库。

## Windows 窗口缩放

连续缩放期间，[宿主](../windows/runner/flutter_window.cpp)保留 Flutter 子窗口的绘制表面，只在拖动越界时扩容。主窗口裁剪多余部分。[WindowsViewport](../lib/src/app/windows_viewport.dart)按物理像素和实时 DPI 换算客户区，导航、弹层和鼠标命中使用相同布局。松手后恢复精确尺寸。最大化和还原走系统窗口流程。

紧凑布局保留现有主题和文本样式，只对可见侧栏和设置页的间距、圆角做插值。后台页保留上次的可见尺寸与间距。桌面端可复查[缩放、紧凑布局和圆角命中](../test/ui/desktop_resize_test.dart)、[下拉菜单](../test/ui/select_test.dart)及[拖动编辑](../test/ui/dashboard_drag_test.dart)。

## Windows 帧耗时复测

[测量入口](../tool/measure_windows.dart)在内存中建立示例账号与 2,000 场对局，战绩每页显示 50 场。预热后依次测量跨页导航、侧栏收展 10 次，以及以 640 毫秒为一次的列表滚动，共 4 次。[窗口脚本](../tool/windows/resize_sample.ps1)仅操作本次创建的 Profile 进程，分别模拟缩小后还原、放大后还原两种拖动，每组 120 步，以每秒 60 步为目标。每步检查绘制区域覆盖客户区，松手时两者必须相等。随后开合出装英雄菜单 8 次、切换紧凑布局 6 次。使用 Flutter 的 `FrameTiming` 分别统计构建和光栅化耗时。

从工程根目录运行以下命令。程序会在采样结束后退出，结果写入 `build/windows-frame-times.json`。如已有 `build/preview-icons.json`，测量时会载入其中的示例图片。正常的发行构建使用 `lib/main.dart`。

```powershell
flutter build windows --profile --no-pub -t tool/measure_windows.dart
Start-Process -FilePath .\build\windows\x64\runner\Profile\DeadlockAtlas.exe -WorkingDirectory (Get-Location).Path -WindowStyle Hidden -Wait
Get-Content -LiteralPath .\build\windows-frame-times.json
```

0.4.0 在 1457 × 953 物理像素窗口中载入示例图片后的一次采样如下。P95 表示 95% 的帧耗时不超过该数值。硬件、显示缩放与刷新率都会影响结果。

| 操作 | 帧数 | 构建 P95 | 光栅化 P95 |
| --- | ---: | ---: | ---: |
| 页面切换 | 410 | 0.58 ms | 2.87 ms |
| 侧栏收展 | 359 | 4.21 ms | 3.41 ms |
| 战绩滚动 | 523 | 1.39 ms | 3.38 ms |
| 缩小后还原 | 164 | 8.79 ms | 3.25 ms |
| 放大后还原 | 185 | 6.48 ms | 3.95 ms |
| 英雄下拉菜单 | 510 | 0.83 ms | 2.00 ms |
| 紧凑布局 | 440 | 2.22 ms | 2.02 ms |

同机优化前，缩小后还原耗时 5.519 秒，光栅化 P95 为 39.74 ms。优化后耗时 1.984 秒，拖动期间没有扩容。向外放大再还原耗时 1.984 秒，期间扩容一次，构建和光栅化各有一帧超过 16.67 ms。紧凑布局构建 P95 由 25.66 ms 降至 2.22 ms。这里统计的是独立测试窗口的引擎帧时序，实际鼠标输入和系统合成还会影响体感。

本次运行只发起了一次模拟战绩列表请求。复测时检查 `complete`、`errors` 和 `historyRequests`，同时留意页面切换后是否重复加载。
