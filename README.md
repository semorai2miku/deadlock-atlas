# 异锁图鉴 · Deadlock Atlas

**Windows x64 预览版 0.7.0**。用 Flutter 查看赛后战绩和玩家排行，按比赛时间复盘装备与技能，按补丁和段位统计英雄表现，查图鉴与社区出装。应用直接访问 [Deadlock API](https://api.deadlock-api.com/docs) 和 [Steam 官方公告](https://store.steampowered.com/news/app/1422450?l=schinese)，通过本机 SQLite 复用公开数据，无需自建服务器。

![异锁图鉴的个人战绩](docs/previews/atlas-dark.png)

[首页](docs/previews/atlas-home.png) · [组件吸附](docs/previews/atlas-snap.png) · [出装选英雄](docs/previews/atlas-guide-menu.png) · [更新日志](docs/previews/atlas-updates.png) · [收起侧栏](docs/previews/atlas-collapsed.png) · [浅色战绩](docs/previews/atlas-profile.png) · [整场记分板](docs/previews/atlas-match.png) · [经济走势](docs/previews/atlas-trend.png) · [英雄胜率](docs/previews/atlas-stats.png) · [筛选段位](docs/previews/atlas-stats-range.png)

[全局段位榜](docs/previews/atlas-ranks-global.png) · [英雄玩家榜](docs/previews/atlas-ranks-hero.png) · [装备与技能回放](docs/previews/atlas-playback-wide.png) · [浅色回放](docs/previews/atlas-loadout-middle.png)

[物品图鉴](docs/previews/atlas-items.png) · [宽屏](docs/previews/atlas-items-wide.png) · [浅色](docs/previews/atlas-items-light.png) · [窄窗](docs/previews/atlas-items-narrow.png) · [被动效果](docs/previews/atlas-item-detail.png) · [主动效果](docs/previews/atlas-item-active.png) · [合成材料](docs/previews/atlas-item-components.png)

以上截图由 Windows 上的 Flutter 界面渲染。玩家、比赛、统计和公告为示例，配合公开图鉴素材和 Steam 通用头像。发行包不预填账号。

## 第一次使用

1. 从开始菜单启动安装版，或完整解压免安装 ZIP 再打开 `DeadlockAtlas.exe`。程序依赖同目录的 DLL 和 `data`。
2. 在[「我的」](docs/previews/atlas-connect.png)里选择「识别本机 Steam」，核对好友代码和 Steam ID 后确认关联。也可以手动填入好友代码、Steam ID 或数字主页链接。只在主动识别时读取当前 Windows 用户下 Steam 的 `ActiveUser` 数字值，不读取密码、令牌或登录文件。关联仅用于选择默认玩家，不能验证所有权。
3. 在「首页 → 编辑首页」拖动卡片，松开后吸附到蓝框所在位置。按 `Ctrl+S` 保存，按 `Esc` 放弃修改。用 `Ctrl+B` 收展侧栏，用 `Ctrl+K` 临时查询玩家或比赛。[设置](docs/previews/atlas-settings.png)中可以关闭过渡动画。

| 页面 | 可以做什么 |
| --- | --- |
| 首页 | 拼接个人概览、最近对局、常用英雄、英雄胜率、收藏出装、公开对局、更新日志与快捷搜索 |
| 我的 | 查看头像、段位和近期变化。按英雄和模式[筛选战绩](docs/previews/atlas-filtered.png)时，胜率、KDA 和近期走势同步更新。每页 10、20 或 50 场，输入页码按回车即可跳转 |
| 搜索 | 通过昵称选择同名用户，或按数字 ID 查看玩家。按比赛号打开与战绩行相同的对局详情 |
| 数据 | 按补丁、平均段位和模式查询英雄胜率。选择英雄查看装备使用率、胜率、场次与购买时间 |
| 排行 | 按全球段位积分查看玩家，或选定一个英雄查看其玩家排行。每页 100 人，支持跳页和本页筛选，点击玩家直接查看对应天梯战绩 |
| 图鉴 | 查看英雄武器、成长和技能升级。按价格对照武器、元灵、活力装备，搜索属性和效果，在详情内查看合成关系 |
| 出装 | 按头像、名称或拼音选择英雄，结合近期修改、收藏和实战样本查看社区方案。保存副本后可独立调整顺序和备注 |
| 更新 | 启动时检查 Steam 官方简体中文公告，缺少译文时显示英文。可本地检索、离线阅读，同一事件的中英文支持切换 |

**从排行看出装**　在「排行 → 英雄排行」选择英雄，点玩家，再从天梯战绩打开对局。记分板左侧头像和名字打开玩家战绩，同行的数值或空白处进入本局明细。拖动时间条查看当时的装备和技能，切换玩家可对比同一时刻的选择。返回键按打开顺序逐层返回。

**统计口径**　个人胜率按所选范围内去重且胜负明确的对局计算。最近胜率只看这个范围内最近 20 场中的明确结果。翻页不改变统计范围。英雄胜率榜默认跟随最新官方补丁，按相邻补丁公告的时间划分版本，并向内取整到小时。对局开局时间决定归属，未单独公告的热修无法精确拆分。段位滑块按双方平均段位过滤。筛选范围与缺失数据的处理见 [Windows 使用说明](docs/windows.md)。

**网络与本机数据**　首次读取需要网络，API 可能延迟、限频或缺少记录。查询会向 `api.deadlock-api.com` 发送玩家昵称或数字 ID、比赛号与筛选条件。图片来自官方素材接口、`assets-bucket.deadlock-api.com` 和 `avatars.steamstatic.com`。公告请求发往 `store.steampowered.com`，不携带玩家身份。昵称候选列表不入库。可分别清理最近查询和缓存，保留关联、首页布局、外观、个人出装和公告归档。应用不读取游戏内存，不注入游戏进程。

## 运行

开发基线为 Flutter 3.50.4 stable 和 Dart 3.14.4。使用项目提交的 `pubspec.lock`，首次启动需要下载依赖。以下命令从工程根目录执行。

```sh
flutter doctor -v
flutter pub get --enforce-lockfile
flutter run -d windows
```

VS Code 中可以按 F5 选择 Windows。当前优先验证桌面端，Android 和 iOS 工程留待稳定版迁移。保留的 Luma UI 组件画廊可用 `flutter run -d windows --dart-define=LUMA_GALLERY=true` 单独启动。画廊只读写外观偏好，不会查询战绩。

[组件总览](docs/previews/overview.png) · [深色控件](docs/previews/controls.png) · [移动端画廊预览](docs/previews/android.png)

## 从哪里读代码

| 入口 | 职责 |
| --- | --- |
| [main.dart](lib/main.dart) 和 [应用装配](lib/src/app/providers.dart) | 创建 Riverpod 作用域，装配并释放数据库和 HTTP 客户端 |
| [玩家与图鉴](lib/src/atlas) | 账号格式转换、胜率统计、英雄和装备模型、本机收藏 |
| [数据接口](lib/src/deadlock) | 组织查询，校验公开数据结构并裁减缓存字段 |
| [Windows 界面](lib/src/desk) 和 [桌面应用装配](lib/src/app/atlas_app.dart) | 页面共享状态、导航、按需关联 Steam、刷新和异常恢复 |
| [foundation.dart](lib/foundation.dart) | 纯 Dart 命令、工作单元、偏好契约和公开资源缓存 |
| [storage.dart](lib/storage.dart) 和 [network.dart](lib/network.dart) | Drift、SQLite 和 Dio 适配器 |
| [luma_ui.dart](lib/luma_ui.dart) | 主题、导航、布局、控件、状态与弹层的统一入口 |
| [外观模块](lib/src/appearance) 和 [组件画廊](lib/src/gallery) | 跟踪一次设置变更从 UI 到数据库的完整过程 |

建议先看[分层与扩展指南](docs/architecture.md)，再看[Windows 设计](docs/windows.md)、[组件用法](docs/components.md)和[视觉规范](docs/visual-language.md)。

## 检查

Windows 可用 `pwsh -File tool/check.ps1` 一次完成依赖锁定、格式、静态分析与全量测试。已有完整缓存时可加 `-Offline`。其他平台可以分别执行以下命令。

```sh
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze --no-pub --fatal-infos
flutter test --no-pub
```

修改表定义时运行 `dart run build_runner build --build-filter=lib/src/storage/database.g.dart`，提交生成文件和迁移测试。常规开发不需要常驻代码生成进程。

另可单独运行 `flutter test --no-pub tool/verify_public_api.dart` 验证公开接口。该命令会联网，使用公开比赛和内存数据库，不读取本机 Steam 账号。运行 `flutter test --no-pub tool/render_atlas.dart` 可在 Windows 生成界面截图。截图工具默认离线，缺少预览图标时显示文字占位。需要匹配真实图标时，先执行 `flutter test --no-pub --dart-define=ATLAS_PREVIEW_IMAGES=true tool/verify_public_api.dart`。公开素材写入忽略的 `build/preview-icons.json`，不含真实玩家资料。

只看图鉴时，运行 `flutter test --no-pub --dart-define=ATLAS_PREVIEW_ITEMS=true tool/render_atlas.dart`。包含真实物品图标的预览需要先按上文准备公开素材。

用 `flutter test --no-pub --dart-define=ATLAS_PREVIEW_MOTION=true tool/render_atlas.dart` 同时录制拖动预览。输出的 `build/atlas-previews/dashboard-motion.png` 是一段循环播放的 APNG，展示两次跨列拖动和放手吸附。该工具使用 Flutter 测试时钟，真实性能见 [Windows 帧耗时复测](docs/architecture.md#windows-帧耗时复测)。

## 本地构建

```sh
flutter build windows --release
```

Windows 可从 `build/windows/x64/runner/Release/DeadlockAtlas.exe` 启动。应用显示名为「异锁图鉴 · Deadlock Atlas」，保留现有 `dev.semorai.luma` 标识和 `luma` Dart 包名。移动端应用标识和发布签名在迁移时确定。

### Windows 安装包

完成 Windows x64 Release 构建后，运行 [PowerShell 脚本](tool/package_windows.ps1)。第一条命令检查文件，第二条命令使用系统内的 Windows Installer、MakeCab、.NET Framework 编译器和 Visual Studio 的 x64 运行库离线打包。

```powershell
pwsh -File tool/package_windows.ps1 -CheckOnly
pwsh -File tool/package_windows.ps1
pwsh -File tool/verify_windows_package.ps1
```

在 `build/installer` 输出 `Deadlock-Atlas-Setup-x64.exe`、其内嵌的 MSI 和免安装 ZIP。安装程序经过用户确认后安装到 `%LOCALAPPDATA%\Programs\Deadlock Atlas` 并添加开始菜单快捷方式。脚本只做本地打包，不签名、不上传。正式发布前需完成签名并验证首次安装、覆盖升级、卸载和用户数据保留。

[校验脚本](tool/verify_windows_package.ps1)面向本地构建产物，使用 Windows Installer 的管理提取模式核对版本、内嵌 MSI、ZIP、Flutter Release 文件和运行库签名。解压目录与日志留在 `build/installer/verify-*`，不会安装或启动应用。

显式传入 `-Compiler ISCC.exe` 可使用保留的 [Inno Setup 配置](tool/windows_setup.iss)。两种安装器的升级标识独立，请勿混用安装渠道。

## 开源与凭据

本仓库可独立发布。公开内容域名、GitHub Releases 地址和验签公钥可随客户端分发。即使通过 `--dart-define` 注入，编译进客户端的值也应视为公开。不要在客户端放入发布令牌、管理员凭据、付费 API 的私密密钥或签名私钥。

如需新增本机配置示例，在 `.env.example` 中只写占位值。忽略规则只能预防误添加文件。首次公开前检查暂存区、历史提交和发布附件，发现已提交的凭据应先撤销或轮换。
