# 异锁图鉴 · Deadlock Atlas

面向 Deadlock 玩家的非官方数据工具。**0.2.0 Windows x64 预览版**可以关联本机常用角色、查询公开战绩、复盘对局、查看英雄图鉴和保存出装。应用直接访问 [Deadlock API](https://api.deadlock-api.com/docs)，使用 SQLite 缓存结果，无需运行自己的服务端。

![战绩查询首页](docs/previews/atlas-home.png)

[关联入口](docs/previews/atlas-connect.png) · [我的角色](docs/previews/atlas-profile.png) · [深色战绩页](docs/previews/atlas-dark.png) · [单场复盘](docs/previews/atlas-match.png)

截图来自 Flutter 渲染，使用示例玩家与对局数据，英雄小图来自 Deadlock API。发行包不会预填示例账号。

## 第一次使用

1. 在 Windows 上打开 `DeadlockAtlas.exe`。安装版可以从开始菜单打开。免安装版需要先完整解压 ZIP，保留同目录的 DLL 和 `data`。
2. 登录电脑上的 Steam 客户端，进入「我的角色 → 识别本机 Steam」。核对好友代码和 17 位 Steam ID，再点「确认关联」。识别不到时可手动输入好友代码、Steam ID 或 `steamcommunity.com/profiles/` 开头的完整数字主页链接。
3. 下次启动直接显示该玩家的战绩。用 `Ctrl+K` 查其他玩家或按比赛号复盘，临时查询会保留原关联。「我的角色」可以更换账号、解除关联或查看常用英雄的两种统计范围。

**数据范围**　战绩按时间排序、按比赛号去重。最近胜率取最新 20 场中胜负明确的个人结果，未计分和未知记录不计入分母。「全部收录」指接口本次返回的全部历史，可能有缺漏和延迟。段位缺失会显示暂无记录。应用不读取游戏内存，不提供实时对局监控。

**本机关联**　只有点击识别才读取 Steam 在当前 Windows 用户下的 `ActiveUser` 数字值。应用不会收集密码、令牌或登录文件。这种关联只选择默认查询对象，无法证明账号所有权，也没有接入 [Steam 官方身份验证](https://partner.steamgames.com/doc/features/auth?l=schinese)。

**网络与存储**　首次获取资料需要网络。玩家查询会将数字 ID 提交至 `api.deadlock-api.com`，缩略图按需从 `assets-bucket.deadlock-api.com` 获取。缓存有效时复用本地结果，过期时尝试刷新，缓存可用时会在请求失败后标明上次同步时间。最近查询和缓存可在「设置」分别清除。清缓存保留本机关联、外观和个人出装副本。出装副本可调整购买顺序、删除物品和修改备注，不回写社区。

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

另可单独运行 `flutter test --no-pub tool/verify_public_api.dart` 验证公开接口。该命令会联网，使用公开比赛和内存数据库，不读取本机 Steam 账号。运行 `flutter test --no-pub tool/render_atlas.dart` 可在 Windows 生成界面截图。截图工具默认离线，缺少预览图标时显示文字占位。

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

本地配置示例使用 `.env.example`，只写占位值。忽略规则只能预防误添加文件。首次公开前检查暂存区、历史提交和发布附件，发现已提交的凭据应先撤销或轮换。
