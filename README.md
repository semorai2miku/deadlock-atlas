# 异锁图鉴 · Deadlock Atlas

非官方玩家数据工具，数据来自 [Deadlock API](https://api.deadlock-api.com/docs/)。查看个人战绩、对比玩家段位、复盘装备和技能，或离线阅读中英文 WIKI。Windows x64 和 Android 共用 Flutter 界面与本机 SQLite 数据层，无需注册账号。

**[下载 0.7.4](https://github.com/semorai2miku/deadlock-atlas/releases/tag/v0.7.4)** · [Windows Setup](https://github.com/semorai2miku/deadlock-atlas/releases/download/v0.7.4/Deadlock-Atlas-0.7.4-Setup-x64.exe) · [Android APK](https://github.com/semorai2miku/deadlock-atlas/releases/download/v0.7.4/Deadlock-Atlas-0.7.4-android.apk) · [Windows ZIP](https://github.com/semorai2miku/deadlock-atlas/releases/download/v0.7.4/Deadlock-Atlas-0.7.4-windows-x64.zip) · [SHA-256](https://github.com/semorai2miku/deadlock-atlas/releases/download/v0.7.4/SHA256SUMS.txt)

**Windows**　从 0.7.3 升级请先保存编辑中的内容，直接运行新版 Setup。向导自动定位已安装目录并请求客户端退出。已安装早期 0.7.4 时，请重新下载 Setup，选择同版修复，无需卸载。

**Android 7.0+**　下载通用 APK，已安装 0.7.4 时也可直接覆盖安装，保留本机账号、出装和偏好。详见[手机使用与签名说明](docs/android.md)。

[手机战绩](docs/previews/atlas-android-profile.png) · [编辑手机首页](docs/previews/atlas-android-home-edit.png) · [底部导航编辑](docs/previews/atlas-android-navigation.png) · [手机出装](docs/previews/atlas-android-builds.png)

The Android APK is signed. Windows builds are unsigned. Select English in Setup or in **设置 → 通用 → 语言**. Existing preferences are preserved. [Luma UI](https://github.com/semorai2miku/luma-ui) is available separately.

![异锁图鉴的个人战绩](docs/previews/atlas-dark.png)

[首页](docs/previews/atlas-home-dark.png) · [原位编辑](docs/previews/atlas-edit-dark.png) · [磁吸换位](docs/previews/atlas-snap.png) · [社区出装](docs/previews/atlas-community-list.png) · [自定义方案](docs/previews/atlas-community-editor.png) · [游戏公告](docs/previews/atlas-updates.png) · [整场记分板](docs/previews/atlas-match.png) · [经济走势](docs/previews/atlas-trend.png) · [英雄胜率](docs/previews/atlas-stats.png)

[亚洲榜](docs/previews/atlas-asia.png) · [全局段位榜](docs/previews/atlas-ranks-global.png) · [英雄玩家榜](docs/previews/atlas-ranks-hero.png) · [装备与技能回放](docs/previews/atlas-playback-wide.png) · [浅色回放](docs/previews/atlas-loadout-middle.png)

[物品图鉴](docs/previews/atlas-items.png) · [宽屏](docs/previews/atlas-items-wide.png) · [浅色](docs/previews/atlas-items-light.png) · [窄窗](docs/previews/atlas-items-narrow.png) · [被动效果](docs/previews/atlas-item-detail.png) · [主动效果](docs/previews/atlas-item-active.png) · [合成材料](docs/previews/atlas-item-components.png)

[技能与特性](docs/previews/atlas-wiki-billy.png) · [武器](docs/previews/atlas-wiki-weapon.png) · [物品机制](docs/previews/atlas-wiki-item.png) · [战斗](docs/previews/atlas-wiki-combat.png) · [地图](docs/previews/atlas-wiki-map.png) · [对局 · English](docs/previews/atlas-wiki-modes-en.png) · [外观](docs/previews/atlas-appearance.png) · [关于](docs/previews/atlas-about.png) · [安装](docs/previews/atlas-setup-tasks.png) · [卸载](docs/previews/atlas-uninstall.png)

[资源地图](docs/previews/atlas-map-field.png) · [战术推演](docs/previews/atlas-map-tactics.png) · [赛后回放](docs/previews/atlas-map-replay.png) · [武器对比](docs/previews/atlas-wiki-comparison.png) · [机制试算](docs/previews/atlas-wiki-resists.png) · [加点](docs/previews/atlas-wiki-skills.png) · [合成差价](docs/previews/atlas-wiki-recipe.png) · [更新提示](docs/previews/atlas-update-available.png)

应用截图来自 Windows 上的 Flutter 界面，玩家、比赛、统计和公告使用示例数据与公开素材。安装和卸载截图来自 WPF 向导，系统标题栏由 Windows 绘制。发行包不预填账号。

## 第一次使用

1. Windows 运行 Setup 选择简体中文或 English，或将 ZIP 完整解压到单独目录，启动 `DeadlockAtlas.exe`。Android 直接打开 APK。三个文件都可对照发布页的 SHA-256 校验。
2. 在[「我的」](docs/previews/atlas-connect.png)输入好友代码、Steam ID 或主页链接。Windows 还可以识别本机 Steam 的 `ActiveUser`，核对后确认关联。关联只选择默认玩家。[尚无公开对局](docs/previews/atlas-no-games-profile.png)时可查看账号并刷新，或更换关联。
3. 点[首页右上角的铅笔](docs/previews/atlas-edit-dark.png)原位编辑，拖动卡片到预览位置，点勾或按 `Ctrl+S` 保存，按 `Esc` 取消。用 `Ctrl+B` 收展侧栏，用 `Ctrl+K` 查询玩家或比赛。在[通用设置](docs/previews/atlas-settings.png)选择语言、布局、动画和关闭行为，在[外观](docs/previews/atlas-appearance.png)中选择主题色。新安装默认使用深色界面和蓝色主题，升级保留已有偏好。

| 页面 | 可以做什么 |
| --- | --- |
| 首页 | 拼接个人概览、最近对局、常用英雄、英雄胜率、收藏出装、公开对局、更新日志与快捷搜索 |
| 我的 | 查看头像、段位和近期变化。按英雄和模式[筛选战绩](docs/previews/atlas-filtered.png)时，胜率、KDA 和近期走势同步更新。每页 10、20 或 50 场，输入页码按回车即可跳转 |
| 搜索 | 通过昵称选择同名用户，或按数字 ID 查看玩家。按比赛号打开与战绩行相同的对局详情 |
| 数据 | 按补丁、平均段位和模式查询英雄胜率。选择英雄查看装备使用率、胜率、场次与购买时间 |
| 排行 | 选择测试赛季 1 或 2，查看全局或英雄榜。切换地区后按本区重新排名，每页最多 100 人，可跳页或在当页按昵称、账号筛选 |
| WIKI | 横向切换物品、英雄、战斗、地图和对局。支持双语查找、选择复制、对照物品合成及英雄特性、武器与技能 |
| 出装 | 按英雄查看社区热门、总收藏或最近更新，保留原名、作者与段位。复制出装 ID，或编辑自己的装备分组与技能顺序 |
| 更新 | 启动时检查 Steam 官方简体中文公告，缺少译文时显示英文。可本地检索、离线阅读，同一事件的中英文支持切换 |
| 设置与关于 | 选择主题和语言、查看缓存用量。Windows 可关闭到托盘，手机可编辑底部导航。启动时检查新版，可跳过或稍后提醒。关于页提供手动检查、作者联系方式和源码入口 |

**从排行看出装**　在「排行 → 英雄排行」选择英雄，点玩家，再从天梯战绩打开对局。记分板左侧头像和名字打开玩家战绩，第二列为入场段位或近期天梯徽章，悬停可查看口径。点击徽章、数值或空白处进入本局明细。拖动时间条查看当时的装备和技能，切换玩家可对比同一时刻的选择。返回键按打开顺序逐层返回。

**统计口径**　个人胜率按所选范围内去重且胜负明确的对局计算。最近胜率只看这个范围内最近 20 场中的明确结果。翻页不改变统计范围。英雄胜率榜默认跟随最新官方补丁，按相邻补丁公告的时间划分版本，并向内取整到小时。对局开局时间决定归属，未单独公告的热修无法精确拆分。段位滑块按双方平均段位过滤。筛选范围与缺失数据的处理见 [Windows 使用说明](docs/windows.md)。

**社区出装**　按实际开局选用场次显示已发布方案。在[出装详情](docs/previews/atlas-community-detail.png)切换常规和可选装备，复制原方案 ID。「收藏」保留作者的只读原作，「保存」创建可编辑的本机副本。收藏和副本都可以按英雄筛选。从[「我的收藏」](docs/previews/atlas-community-favorites.png)返回后保留社区列表的筛选、页码和滚动位置。Windows 上关闭游戏并确认目标 Steam 账号后，可以将编辑结果写入游戏的私人出装。操作前会备份原文件，详见[写入与恢复](docs/windows.md#社区出装与私人方案)。

**双语 WIKI**　随包提供 44 位英雄、44 把主武器、176 个技能、242 条物品资料和 25 篇机制文章。正文与数值可离线查阅，图片按需缓存。图文旁可以对比英雄、试算伤害和装备差价、尝试技能加点。维护者可单独修改 [wiki/atlas.json](wiki/README.md) 发布资料。取材、翻译和同步流程见[资料库说明](docs/wiki.md)。

**地图推演与回放**　在「WIKI → 地图」查看营地、建筑和资源。用时间轴两侧的按钮跳到上一个或下一个关键时间。战术页可布阵、绘制曲线、放置标记，按步骤选择、移动或删除，Windows 还可将当前地图复制为图片。赛后回放与装备、技能共用对局时间，缺少公开采样时无法显示轨迹。

**网络与本机数据**　战绩和统计首次查询需要网络，公开 API 可能延迟、限频或缺少记录。昵称、玩家 ID、比赛号和统计条件会发送给 Deadlock API。图标和头像来自游戏素材服务及 Steam，公告来自 [Steam](https://store.steampowered.com/news/app/1422450?l=schinese)。WIKI 从 GitHub 读取公开资料。启动时从 GitHub 检查正式版。选择更新后，Windows 安装版下载并校验 Setup，在原路径升级。Android 交给浏览器下载 APK，由系统确认安装。清除缓存会一并移除最近查询，保留账号关联、首页布局、外观、个人出装和公告归档。应用不读取游戏内存，不注入游戏进程。

## 运行

开发基线为 Flutter 3.50.4 stable 和 Dart 3.14.4。使用项目提交的 `pubspec.lock`，首次启动需要下载依赖。以下命令从工程根目录执行。

```sh
flutter doctor -v
flutter pub get --enforce-lockfile
flutter run -d windows
```

VS Code 中可以按 F5 选择 Windows。手机调试可用 `flutter devices` 查看设备，再运行 `flutter run -d <设备ID>`。调试版有独立包名。保留的 Luma UI 组件画廊可用 `flutter run -d windows --dart-define=LUMA_GALLERY=true` 单独启动。画廊只读写外观偏好，不会查询战绩。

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

运行 `flutter test --no-pub --dart-define=ATLAS_PREVIEW_WIKI=true --dart-define=ATLAS_EXAMPLES=true tool/render_atlas.dart` 生成英雄、物品与机制示例。使用 `--dart-define=ATLAS_PREVIEW_MAP=true` 生成地图和示例对局回放。设置 `ATLAS_VERIFY_CATALOG=true` 运行 `test/ui/wiki_test.dart test/ui/wiki_lessons_test.dart` 可在 340 像素宽和 150% 字号下逐条检查图鉴与文章。

只看图鉴时，运行 `flutter test --no-pub --dart-define=ATLAS_PREVIEW_ITEMS=true tool/render_atlas.dart`。包含真实物品图标的预览需要先按上文准备公开素材。

用 `flutter test --no-pub --dart-define=ATLAS_PREVIEW_MOTION=true tool/render_atlas.dart` 同时录制拖动预览。输出的 `build/atlas-previews/dashboard-motion.png` 是一段循环播放的 APNG，展示两次跨列拖动和放手吸附。该工具使用 Flutter 测试时钟，真实性能见 [Windows 帧耗时复测](docs/architecture.md#windows-帧耗时复测)。

## 本地构建

每次交付递增一个补丁号和一个构建号，例如 `0.7.3+10` → `0.7.4+11`。准备下一版时执行一次 `pwsh -File tool/release_version.ps1 -Next`，加 `-WhatIf` 可预览。普通提交、重复编译和打包均不升版。版本以 [pubspec.yaml](pubspec.yaml) 为准。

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

Windows 默认生成 `build/installer/Deadlock-Atlas-Setup-x64.exe`。MSI 嵌入 Setup，安装后 `Uninstall.exe` 与 `DeadlockAtlas.exe` 在同一目录。[语言选择框](docs/previews/atlas-setup-language.png)默认跟随 Windows 显示语言，新用户的应用沿用所选语言。向导默认安装到 `%ProgramFiles%\Deadlock Atlas`，可修改[安装位置](docs/previews/atlas-setup-location.png)，分别选择[桌面和开始菜单快捷方式](docs/previews/atlas-setup-tasks.png)。点「安装」时请求管理员确认。检测到已安装版本时沿用原目录和已有快捷方式选项。重复安装相同版本可修复缺失文件。旧的按用户安装版请先卸载。

从 Windows「已安装的应用」或安装目录的 `Uninstall.exe` 打开同一个[卸载向导](docs/previews/atlas-uninstall.png)。默认保留个人数据。点「卸载」会再次确认，确认后关闭该安装目录中的程序并卸载，未保存的修改会丢失。只有取消勾选、确认删除且成功卸载后，才清理当前 Windows 用户的应用数据库。**同一用户的免安装版也使用这份数据**。升级和直接用 MSI 移除程序都保留数据。详见[卸载范围](docs/windows.md#安装与卸载)。

[校验脚本](tool/verify_windows_package.ps1)执行向导导航与关闭事件测试，用临时文件验证卸载的数据保留选项。随后检查 Windows 卸载入口、直接从 Setup 提取的 MSI、Flutter Release 文件、随包 WIKI 和运行库签名。验证不会安装应用或访问真实用户数据库。预览在 `build/installer/previews`，解压与日志在 `build/installer/verify-*`。Windows 0.7.4 为未签名构建，验证范围不含在真实用户环境安装、升级和卸载。

准备 GitHub Release 时，给打包和校验命令都追加 `-ForGitHubRelease`，额外生成并校验同版本 Windows ZIP。ZIP 不含卸载器。上述命令只生成本地文件。Android 使用[独立构建与签名脚本](docs/android.md#构建与校验)，与 Windows 使用同一个版本号。

[Inno Setup 备用配置](tool/windows_setup.iss)使用另一套安装标识，不支持本向导的数据清理选项。默认构建无需 Inno Setup，两种渠道请勿混装。

## 许可与贡献

作者 [semorai2miku](https://github.com/semorai2miku)。异锁图鉴与 [Luma UI](https://github.com/semorai2miku/luma-ui) 的自有代码均以 [GPL-3.0-only](LICENSE) 发布。取材自 [The Deadlock Wiki](https://deadlock.wiki/) 的选编和翻译内容使用 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/)。游戏素材及其他第三方内容另见[第三方声明](THIRD_PARTY_NOTICES.md)。

## 发布凭据

发布时保留[图鉴署名和非商业共享条件](docs/wiki.md)。公开内容域名、GitHub Releases 地址和验签公钥可随客户端分发。即使通过 `--dart-define` 注入，编译进客户端的值也应视为公开。不要在客户端放入发布令牌、管理员凭据、付费 API 的私密密钥或签名私钥。

如需新增本机配置示例，在 `.env.example` 中只写占位值。忽略规则只能预防误添加文件。首次公开前检查暂存区、历史提交和发布附件，发现已提交的凭据应先撤销或轮换。
