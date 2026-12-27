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
| 导航 | [AtlasShell](../lib/src/desk/shell.dart) 按需挂载，切页只发出导航通知。[LumaRetainedPage](https://github.com/semorai2miku/luma-ui/blob/v0.1.0/lib/src/responsive.dart) 让不可见的页面停用焦点和动画，并沿用上次布局尺寸 |
| 首页 | [布局模型](../lib/src/atlas/dashboard.dart)保存模块标识、顺序与宽度。[编辑器](../lib/src/desk/dashboard_editor.dart)让原有卡片留在同一个滚动视图内，将草稿布局交给 [LumaSnapGrid](https://github.com/semorai2miku/luma-ui/blob/v0.1.0/lib/src/snap_grid.dart) 预览和换位，保存时再写入 |
| 战绩与单局 | [BattleLog](../lib/src/atlas/battle_log.dart) 先筛选已去重的记录，概览与近期走势使用同一份筛选结果。翻页只切片，输入页码在提交时才触发跳转。[MatchReport](../lib/src/atlas/reports.dart) 根据队伍和采样时刻计算总量。[MatchDetails](../lib/src/desk/report_page.dart) 在比赛号、首页和玩家详情间复用 |
| 玩家排行 | [LadderFilter 和 LadderPage](../lib/src/atlas/leaderboard.dart) 提供测试赛季 1、2，按英雄和地区独立分页。[LadderQuery](../lib/src/deadlock/leaderboard_query.dart) 每组读 1,000 个世界名次，每批最多查 100 名玩家的常用服务器。地区榜先按账号去重、再按地区计数，保留并列名次。满 100 人后再取一人判断是否有下一页。每轮最多检查 6 组，未满时可继续加载。只有本页需要[批量查询玩家资料](../lib/src/desk/leaderboard_rows.dart) |
| 版本与段位 | [PatchPeriod 和 RankSpan](../lib/src/atlas/meta.dart) 决定开局时间与段位闭区间。相同的 MetaQuery 生成英雄、装备统计两组参数，避免分母错配。默认跟随最新公告，手选版本与段位保留到本次退出 |
| WIKI 和装备 | [素材映射](../lib/src/deadlock/catalog_codec.dart) 和 [属性转换](../lib/src/deadlock/item_properties.dart) 按语言解析素材。图鉴、实战装备、社区出装、统计面板共享同一份 ItemCatalog。对局内的技能与物品使用 [Loadout](../lib/src/atlas/loadout.dart) 区分 |
| 公告 | [JournalController](../lib/src/desk/journal_controller.dart) 合并启动检查。[UpdateFeed](../lib/src/deadlock/update_feed.dart) 请求固定来源，[解析器](../lib/src/deadlock/updates_codec.dart) 校验游戏、发布方和事件编号。[Journal](../lib/src/atlas/updates.dart) 按事件归并不同语言的正文 |

[玩家战绩](../lib/src/desk/profile.dart)从记分板、单局个人详情或排行打开时，向现有路由栈压入独立页面。返回只关闭最上面一层，搜索状态与关联账号互相独立。英雄排行传递天梯模式和所选英雄，个人页仍可清空筛选。两种列表共用[页码输入](../lib/src/desk/page_jump.dart)。战绩有本机总页数，排行按起始名次查询，不推算总人数。

[出装回放](../lib/src/desk/loadout_playback.dart)由对局页持有当前秒数。每次更换玩家或图鉴时，按时间整理获得、移除、解锁与升级事件。一个时间点内处理完全部变动再冻结快照，按来源区分重新购买的同一物品。拖动时二分定位快照，同一快照期间复用装备与技能组件。切换玩家或打开战绩再返回仍保留对局时刻。

对局列表的附加战斗指标随当前页批量查询。快速翻页期间会取消尚未发出的查询。详情页一次读取整场数据，并批量补充公开昵称。姓名右侧优先显示该场入场段位，匹配和乱斗缺少入场数据时按账号批量查近期天梯段位，悬停可查看来源。时间线只使用事件时间、目标与参与者，缓存不保存地图坐标。原始素材在入库前裁减，较大的 JSON 交给独立的 Dart isolate 解析。图鉴按响应正文复用最近一次解析结果，清缓存时释放对应引用。

## 公告归档

启动时从 SQLite 还原官方公告，空库会尝试导入旧缓存中的官方日志。首页、更新和数据页共用归档。每个进程只自动检查一次。Deadlock API 的补丁目录和 Steam 简体中文公告并行请求，其中一方不可用时，另一方仍可更新。只有补丁目录中的发布时间参与版本划分，其他新闻不会切分统计周期。

首次向 Steam 请求最近 50 条事件，已有至少 10 条中文正文且最新公告距今不足 7 天时请求最近 10 条。以带语言参数的事件链接为存储键，只写入新增或变化的记录。去掉语言参数后，同一事件只显示一次，简中优先，缺译回退英文。旧版第三方专栏的记录保留在原表，读取时排除。响应禁止本地保存时跳过入库，限频时按服务端给出的等待时间重试。

[阅读器](../lib/src/desk/update_reader.dart)按段落惰性构建视图。[段落解析](../lib/src/atlas/update_text.dart)在显示时提取小标题、项目符号和英雄标签，归档保留原始纯文本。公告和偏好都独立于可清理的网络缓存。

## 桌面设置与组件画廊

[设置页](../lib/src/desk/settings_page.dart)分为通用、外观和本地数据。[WindowsDesktop](../lib/src/app/windows_desktop.dart)向宿主传递关闭行为、置顶与托盘菜单语言，并监听系统强调色。启用「退出时最小化」时，关闭键隐藏窗口，最小化键保留任务栏入口。恢复窗口时保持托盘图标。置顶只影响当前窗口。

[明暗切换](../lib/src/app/theme_transition.dart)在可见区域对旧画面做一次短暂淡出。临时图像限制为 250 万像素，窗口缩放、动画结束或切换至关闭动画时释放。非活动页保留自己的主题、选择色和文字样式，再次选中时刷新。窗口测量入口的 `theme` 场景使用内存数据，依次访问全部页面后在设置页连续切换十次。

安装和卸载向导在用户确认操作后按会话、安装路径和产品标识定位应用。[退出请求](../tool/windows/ClientExit.cs)按窗口和请求编号发送。应用等待本地写入，检查后台编辑页的草稿，确认后走原来的退出流程。取消、超时或进程未退出都会阻止后续安装和清理。0.7.3 的兼容逻辑只在已核验的原版窗口上触发它自己的退出菜单。

Windows 每次启动在首屏就绪后[检查应用更新](../lib/src/desk/release_check.dart)，只提醒高于本机且未被忽略的稳定版。仅保存忽略的版本号。关于页手动检查优先，两种检查共享进行中的请求。对话框已打开时等返回再提醒。[ReleaseFeed](../lib/src/deadlock/release_feed.dart)查询 GitHub 最新正式发行版，受限时读取项目固定发布页的重定向。只打开[项目声明](../lib/src/atlas/release.dart)中可构造的地址，附件须匹配版本和平台。没有自动运行安装包的逻辑。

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
| `atlas_storage` | [DriftJournal](../lib/src/atlas_storage/update_journal.dart) 批量归档公告，[WikiArchive](../lib/src/atlas_storage/wiki_archive.dart) 只读访问随包或经校验的本机 WIKI | 网络请求、UI 和加载策略 |
| `luma_ui` 组件包 | Flutter、官方 `material_ui` 和本模块的视觉规范 | 业务、存储、网络和 Riverpod |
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

## 语言与社区出装

主界面通过 [简中](../lib/l10n/atlas_zh.arb)和[英语](../lib/l10n/atlas_en.arb)资源生成类型安全的文案接口。修改 ARB 后运行 `flutter gen-l10n`。无 Flutter 依赖的逻辑使用 [AppLanguage](../lib/src/l10n/language.dart)。用户笔记、出装标题、分组和作者名保留原文。

[社区出装](../lib/src/deadlock/community_feed.dart)按英雄取得使用样本，再批量读取原始发布数据。匹配键包含英雄和出装 ID。翻页位置以服务端候选集计算，筛除无效方案不会造成重复翻页。收藏与最近更新支持直接查找。作者资料和段位独立加载。

[私人方案](../lib/src/atlas/private_build.dart)负责组织装备和加点，[编码器](../lib/src/deadlock/drafts)处理已有文件的结构。Windows 桥接只在用户确认后访问目标账号的文件。[宿主](../windows/runner/steam_builds.cpp)先检查账号、游戏状态与文件内容，保留备份后原子替换。其他平台不提供写入入口。

## 双语 WIKI

[WIKI](../lib/src/desk/catalog_page.dart)横向排列物品、英雄、战斗、地图与对局。首次访问时才构建该栏目，切换后保留选中条目与滚动位置。隐藏页面暂停动画、焦点和悬浮提示。英雄和物品通过内部名称关联[笔记和修订](../lib/src/atlas/wiki.dart)。查找时同时匹配中英文。同步、校对与署名见[维护说明](wiki.md)。

- [ItemShelf](../lib/src/atlas/item_shelf.dart)按售价分组，组内并排展示武器、元灵与活力。非卖品改用物品类型和阶级分组。筛选在本地完成，选中某一类时仍保留其他类别的数量。
- [ItemBoard](../lib/src/desk/item_board.dart)以同一价格下的一排物品为构建单位，只构建可见区域和相邻的行。窗口缩放时只在列数或图标尺寸变化时重新分行，同一显示缩放下复用一份按最大尺寸解码的图标。
- [物品详情](../lib/src/desk/item_details.dart)在右侧阅读区或窄窗单层弹窗内切换合成材料和升级目标，返回时恢复之前选择的基础、增强或异化状态。[属性卡片](../lib/src/desk/wiki_metrics.dart)按数值类型着色，数值和触发条件分开显示。
- [英雄详情](../lib/src/desk/hero_details.dart)将英雄简介、基础属性和武器放在技能前面。宽窗并排展示技能与机制，窄窗上下排列。每个技能按游戏顺序展示三级强化。
- [只读资料库](../lib/src/atlas_storage/wiki_archive.dart)可在首次断网时提供英雄和物品清单。在线时优先使用新版 API 属性，缺少新字段的旧缓存会请求完整正文。清理缓存不删除随包图鉴。参见[数据库校验](../test/atlas/wiki_test.dart)和[详情交互与全量布局测试](../test/ui/wiki_test.dart)。

## 本地数据与请求

`DriftPreferences` 保存长期偏好，`DriftDocuments` 保存可重新下载的公开 JSON。两者分表。缓存按最近校验时间保留，读取不更新排序字段。默认最多保留 512 条和 32 MiB 正文，可通过构造参数调小。SQLite 的空闲页可复用，数据库文件大小还包含索引与页面开销。「管理本机数据」仅统计能由清除缓存操作移除的正文和最近查询字节数。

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

可先读[排行与战绩往返测试](../test/ui/leaderboard_test.dart)、[装备和技能时序测试](../test/atlas/reports_test.dart)、[版本和段位筛选测试](../test/ui/dashboard_test.dart)、[对局详情测试](../test/ui/report_test.dart)、[角色与出装流程](../test/ui/atlas_test.dart)、[界面缩放测试](../test/ui/atlas_layout_test.dart)、[缓存测试](../test/foundation/resource_cache_test.dart)和[偏好测试](../test/app/appearance_test.dart)。HTTP 测试把脚本化响应交给真实 Dio 适配器，SQLite 测试包含内存库和关闭后重开的文件库。

## Windows 窗口缩放

[Windows 宿主](../windows/runner/flutter_window.cpp)将主窗口的客户区与 Flutter 子窗口的绘制区域分开。最大化、还原、拖动都会向 [WindowsViewport](../lib/src/app/windows_viewport.dart)传递实际客户区尺寸。Dart 按当前 DPI 换算，导航、弹窗与鼠标命中只使用可见范围。主窗口负责裁剪，Flutter 在未使用的区域填充当前主题底色。

- 当工作区和当前窗口所需的绘制区域不超过 2560 × 1440 个像素，且额外面积不超过 225 万像素时，保留整个工作区。单个 32 位缓冲区额外占用最多约 8.6 MiB。其他情况在静止时最多额外保留宽 128、高 64 个物理像素。
- 鼠标移过内容、标题栏和边框都不改变绘制区域。窗口实际增大且超出预留范围时才扩容，沿超出边界的方向多留宽 448 或高 240 个物理像素。最大化时只补足缺口。跨屏和大幅扩容仍可能触发同步分配。
- 松开边框并稳定 1.5 秒后按最新工作区重新计算保留面积。若最近 400 毫秒内有本窗口的鼠标或键盘输入，推迟 400 毫秒再检查，最多推迟 4 次。最小化时跳过这次调整。只观察应用自身消息循环。
- 紧凑布局保留现有主题和文本样式，对可见侧栏和设置页的间距、圆角做插值。后台页保留上次的可见尺寸与间距。可复查[缩放和弹窗命中](../test/ui/desktop_resize_test.dart)、[下拉菜单](../test/ui/select_test.dart)及[拖动编辑](../test/ui/dashboard_drag_test.dart)。

## Windows 帧耗时复测

[测量入口](../tool/measure_windows.dart)使用独立 Profile 进程、内存库、示例账号和 2,000 场对局。[窗口脚本](../tool/windows/resize_sample.ps1)只操作本次创建的测试进程。首次最大化测试额外核对进程所有权、窗口类与隐藏状态，防止系统命令让测试窗口显示在桌面上。测量完成后退出，结果写入 `build/windows-frame-times.json`。若有 `build/preview-icons.json` 则加载本地预览素材。正常的发行构建使用 `lib/main.dart`。

从工程根目录运行下列命令。每轮使用一个新进程，更改环境变量即可切换测试模式。

```powershell
flutter build windows --profile --no-pub -t tool/measure_windows.dart
$env:ATLAS_WINDOW_PROBE = 'direct'
Start-Process -FilePath .\build\windows\x64\runner\Profile\DeadlockAtlas.exe -WorkingDirectory (Get-Location).Path -WindowStyle Hidden -Wait
Get-Content -LiteralPath .\build\windows-frame-times.json -Encoding utf8
```

| 模式 | 操作 |
| --- | --- |
| `direct`、`drag` | 启动后直接最大化，或先拖动右下边框。两轮均覆盖最大化、还原、向外移动 12 × 8 像素、松手、缩回及空闲回收 |
| `idle`、`idle-key`、`idle-direct` | 空闲后分别以鼠标悬停、键盘消息或直接命令触发最大化，检查悬停期间的绘制区域 |
| `idle-drag`、`idle-drag-direct` | 空闲后先拖动边框，有或没有边框悬停消息 |
| `minimize` | 调整大小后最小化并等待回收定时器到期，再还原并检查布局与预留空间 |
| `busy` | 在计时器到期前向本进程窗口发送鼠标移动消息，核对操作中和停止后的绘制区域 |
| `steady` | 跨页导航、侧栏收展、战绩滚动、两组连续拖动、出装下拉菜单、紧凑布局。战绩每页显示 50 场 |
| `items` | 打开 WIKI，从实际挂载的网格读取普通物品数，核对已加载随包目录，再执行两组拖动 |
| `theme` | 在全部页面都已访问后连续切换十次深浅色，记录构建和光栅化耗时 |
| `maintenance`、`maintenance-tray`、`maintenance-tray-en` | 配合 `tool/windows/verify_client_exit.ps1` 在独立目录验证安装器关闭应用的行为 |
| `desktop` | 检查关闭策略、任务栏最小化、托盘恢复与会话置顶 |
| `review` | 在英雄榜上下滚动两轮，从第一名的战绩进入一场比赛，在应用内快速来回拖动装备时间条。记录帧时序、实际到达的秒数和附加请求数 |
| `rank` | 打开英雄榜段位选择器，约每 8 毫秒发送一次指针移动，共 240 次，往返 4 轮。记录拖动帧耗时、滑块位置和快捷选项是否复用 |
| `all` | 默认模式。先测试最大化和拖动，再执行 `steady` 的操作。系统最大化会改变窗口状态，单测连续操作时使用 `steady` |

每次运行先核对 `complete` 和 `errors`。首次操作将原生客户区尺寸与 Flutter 实际布局逐次比对。以帧号关联 `FrameTiming`，从系统命令发出计时到目标尺寸的第一帧完成光栅化，记为 `frameMs`。`ms` 只记录原生调用返回时间。松手时尺寸未变，不产生新的 `frameMs`。`frameTrace` 记录预留和回收时的额外帧。隐藏窗口测量不包括实际鼠标输入、桌面合成和显示器呈现。

### 0.7.3 复测

窗口为 1457 × 991，使用随包双语资料和预览图片。表中单位为毫秒，构建与光栅化分别计时。最后一列按两个阶段分别计算超过 16.67 毫秒的帧数。

| 场景 | 采样帧 | 构建 P95 | 光栅化 P95 | 超时帧（构建 / 光栅化） |
| --- | ---: | ---: | ---: | ---: |
| 156 件常规商店装备，缩小 | 230 | 4.34 | 1.96 | 0 / 0 |
| 同一商店，放大 | 201 | 7.23 | 2.99 | 0 / 0 |
| 战绩页缩小 | 147 | 12.21 | 2.62 | 1 / 0 |
| 战绩页放大 | 152 | 9.00 | 2.98 | 0 / 0 |
| 战绩滚动 | 529 | 0.91 | 2.42 | 0 / 0 |
| 侧栏收展 | 378 | 4.08 | 2.61 | 0 / 0 |
| 出装英雄菜单 | 512 | 0.52 | 1.34 | 0 / 0 |
| 紧凑布局 | 452 | 1.36 | 1.21 | 0 / 0 |
| 段位滑块 | 321 | 0.91 | 2.36 | 0 / 0 |
| 英雄榜滚动 | 682 | 1.30 | 2.40 | 0 / 0 |
| 对局时间条 | 284 | 3.19 | 2.41 | 0 / 0 |

战绩页缩小时构建最长一帧为 18.13 毫秒。两次商店拖动都没有重建原生绘制表面。模拟英雄榜滚动仅查询一次排行榜，装备与加点回放从 13 秒拖至全场 1694 秒，额外请求为零。以上为同一台测试机上的单轮结果，不含桌面显示延迟。以下为较早版本测量。

### 快速拖动段位区间

同机 1457 × 953 的 Profile 窗口加载 2,000 场示例对局，使用相同的指针路径各测一轮。拖动时轨道连续跟随指针，整数档位改变时才更新标签。未改变状态的快捷选项沿用原组件，松手吸附到最近档位，点击「应用」后才发起统计查询。

| 实现 | 构建中位数 | 构建 P95 | 光栅化 P95 | 光栅化最大值 |
| --- | ---: | ---: | ---: | ---: |
| 调整前 | 1.33 ms | 2.05 ms | 2.84 ms | 13.68 ms |
| 调整后 | 0.75 ms | 1.07 ms | 2.88 ms | 9.90 ms |

构建 P95 降低约 48%，光栅化 P95 基本持平。此处记录 Flutter 各阶段耗时，实际手感还受机器负载和显示器影响。

### 百人排行与对局复盘

0.7.0 在本机用 1457 × 953 的 Windows Profile 窗口，模拟 2,000 场战绩、207 名上榜玩家和一局 28 分 14 秒的比赛。[示例数据](../tool/preview_feeds.dart)和界面预览共用，运行前载入本机已有图鉴和缩略图。表中为一次测量，单位为毫秒。

| 操作 | 帧数 | 构建 P95 | 绘制 P95 | 构建峰值 | 绘制峰值 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 百人榜上下滚动两轮 | 694 | 1.47 | 2.63 | 3.99 | 9.54 |
| 时间条快速往返四轮 | 285 | 2.62 | 2.21 | 3.79 | 3.37 |

榜单共请求一次排名。时间条每隔约 8 毫秒发出一次指针移动，共 240 次，经过 30 条变动记录，其中 16 条为解锁或升级。实测覆盖第 13 至 1,694 秒，拖动期间未重新请求对局、战绩或图鉴。帧计时只覆盖界面构建和绘制，首次联网、外部 API 延迟和显示器呈现不计入结果。

### 0.7.1 开发期间的窗口复测

在 1457 × 953 的隐藏 Profile 窗口各运行一次 `idle`、`direct`、`busy`、`minimize` 和 `drag`，五次子窗口绘制区域均稳定在 2560 × 1380。最大化后目标尺寸首帧为 10.68 至 18.77 毫秒，中位数 14.26 毫秒。先拖动边框的一轮首帧为 5.22 毫秒。隐藏窗口能验证尺寸和计时，实际桌面合成时的闪白仍需目视确认。

同机复测 `review`，百人榜滚动的构建与绘制 P95 为 1.24 和 2.13 毫秒，时间条拖动为 2.44 和 1.91 毫秒，拖动没有触发额外请求。

### 历史对照 · 首次操作

在同一台 Windows 电脑上交替启动两版 Profile 进程，每种操作各取 5 次完整运行。初始客户区 1457 × 953 物理像素，最大化为 2560 × 1351，缩放 125%。对照组保留 0.4.0 的窗口与页面实现，使用相同的计时方式、预览素材和模拟战绩。直接最大化没有鼠标引导，首次拖动前发送一次边框悬停消息。表内耗时均从实际操作开始计算，不含启动和悬停等待。

| 第一项操作 | 版本 | 目标尺寸首帧中位数 | 首帧范围 | 原生调用中位数 |
| --- | --- | ---: | ---: | ---: |
| 最大化 | 0.4.0 | 17.48 ms | 16.31–24.12 ms | 13.28 ms |
| 最大化 | 0.5.0 | 14.90 ms | 13.01–17.98 ms | 3.87 ms |
| 向外拖动 | 0.4.0 | 19.55 ms | 10.86–43.72 ms | 14.51 ms |
| 向外拖动 | 0.5.0 | 5.83 ms | 4.99–9.75 ms | 0.78 ms |

一次额外的运行在回收检查时客户区变为 0 × 0，未通过校验，已经重测。最小化再还原的测试通过，输入期间也能延后回收。新版 10 次完整运行中有 2 次出现约 109 ms 的回收帧，均发生在最后一次可见尺寸变化约 1.6 秒后。最大化的改善小于首次拖动，样本量有限，实际表现还受设备和桌面合成影响。

另做了空闲后的单次测量。悬停在最大化按钮、应用收到键盘提示、无提示直接最大化，首帧分别耗时 18.09、13.66 和 23.97 ms。空闲后第一次拖边框，有悬停与无悬停时分别为 8.97 和 10.21 ms。无提示的大幅扩容仍可能出现停顿。

### 历史对照 · 连续操作

载入本地示例素材，分别用 `steady` 与 `items` 各采样一次。P95 表示至少 95% 的样本不超过该值。拖动从同一窗口大小开始，每组 120 步，按每秒 60 步请求尺寸变化，每步均核对客户区覆盖情况。物品页载入 156 件普通装备。

| 操作 | 帧数 | 构建 P95 | 光栅化 P95 |
| --- | ---: | ---: | ---: |
| 跨页导航 | 427 | 0.45 ms | 2.21 ms |
| 侧栏收展 | 380 | 3.10 ms | 2.85 ms |
| 战绩滚动 | 542 | 1.17 ms | 2.57 ms |
| 战绩页缩小后还原 | 185 | 8.57 ms | 2.68 ms |
| 战绩页放大后还原 | 197 | 5.96 ms | 3.34 ms |
| 物品页缩小后还原 | 221 | 5.95 ms | 2.71 ms |
| 物品页放大后还原 | 192 | 8.21 ms | 3.68 ms |
| 出装英雄菜单 | 519 | 0.69 ms | 1.66 ms |
| 紧凑布局 | 452 | 1.83 ms | 1.55 ms |

四组拖动从首步到末步均用时 1.984 秒，期间 Flutter 子窗口的绘制尺寸保持不变。物品页最高构建耗时 14.48 ms，最高光栅化耗时 9.54 ms。切页、滚动和更改布局期间，示例账号仅请求了一次战绩列表。
