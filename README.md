# 异锁图鉴 · Deadlock Atlas

面向 Deadlock 玩家的非官方数据工具，计划支持战绩查询、英雄统计与出装攻略。当前可运行版本是 **Luma UI** 中文组件画廊，提供可复用的 Dart 基础能力和基于 Flutter Material 的组件库。画廊只读写本机外观偏好，无需账号、网络或常驻服务。游戏业务尚未接入。

![Windows 浅色总览](docs/previews/overview.png)

[深色输入控件](docs/previews/controls.png) · [Android 竖屏](docs/previews/android.png) · [Android 横屏](docs/previews/landscape.png)

## 运行

开发基线为 Flutter 3.50.4 stable 和 Dart 3.14.4。使用项目提交的 `pubspec.lock`，首次启动需要下载依赖。以下命令从工程根目录执行。

```sh
flutter doctor -v
flutter pub get --enforce-lockfile
flutter run -d windows
```

VS Code 中可以直接按 F5 选择 Windows 或当前设备。手机使用 `flutter devices` 列出的设备 ID。iOS 工程已生成，需要在 [macOS 与 Xcode](https://docs.flutter.dev/deployment/ios) 上继续构建和签名。

## 从哪里读代码

| 入口 | 职责 |
| --- | --- |
| [main.dart](lib/main.dart) 和 [应用装配](lib/src/app/providers.dart) | 创建 Riverpod 作用域，装配并释放数据库和 HTTP 客户端 |
| [foundation.dart](lib/foundation.dart) | 纯 Dart 命令、工作单元、偏好契约和公开资源缓存 |
| [storage.dart](lib/storage.dart) 和 [network.dart](lib/network.dart) | Drift、SQLite 和 Dio 适配器 |
| [luma_ui.dart](lib/luma_ui.dart) | 主题、导航、布局、控件、状态与弹层的统一入口 |
| [外观模块](lib/src/appearance) 和 [组件画廊](lib/src/gallery) | 跟踪一次设置变更从 UI 到数据库的完整过程 |

建议先看[分层与扩展指南](docs/architecture.md)，再看[组件用法](docs/components.md)和[视觉规范](docs/visual-language.md)。

## 检查

Windows 可用 `pwsh -File tool/check.ps1` 一次完成依赖锁定、格式、静态分析与全量测试。已有完整缓存时可加 `-Offline`。其他平台可以分别执行以下命令。

```sh
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze --no-pub --fatal-infos
flutter test --no-pub
```

修改表定义时运行 `dart run build_runner build --build-filter=lib/src/storage/database.g.dart`，提交生成文件和迁移测试。常规开发不需要常驻代码生成进程。

## 本地构建

```sh
flutter build windows --release
flutter build apk --release --split-per-abi
```

Windows 需要保留 `build/windows/x64/runner/Release` 整个目录，双击其中的 `luma.exe`。Android 安装包位于 `build/app/outputs/flutter-apk`，一般手机使用 `app-arm64-v8a-release.apk`。模拟器使用与其 CPU 架构对应的包。

当前显示名为 Luma UI，包标识为 `dev.semorai.luma`。Android Release 仍使用本机开发签名。对外分发前要确定最终标识、版本和独立签名，密钥不得入库。

### Windows 安装包

在 Windows x64 Release 构建完成后，使用 [PowerShell 脚本](tool/package_windows.ps1) 与 [Inno Setup 配置](tool/windows_setup.iss) 打包。第一条命令只检查输入文件，第二条命令需要本机已有 [Inno Setup 7](https://jrsoftware.org/inno-setup/downloads) 的 `ISCC.exe`。若编译器不在 PATH 中，可用 `-Compiler` 指定完整路径。

```powershell
pwsh -File tool/package_windows.ps1 -CheckOnly
pwsh -File tool/package_windows.ps1
```

目标文件为 `build/installer/Deadlock-Atlas-Setup-x64.exe`。配置采用当前用户安装，包含 Flutter 运行文件和 Visual C++ x64 运行库，桌面快捷方式可选。脚本只负责本地构建，不签名、不上传。正式发布前需完成签名并验证首次安装、覆盖升级、卸载及用户数据保留。

## 开源与凭据

本仓库可独立发布。公开内容域名、GitHub Releases 地址和验签公钥可随客户端分发。即使通过 `--dart-define` 注入，编译进客户端的值也应视为公开。不要在客户端放入发布令牌、管理员凭据、付费 API 的私密密钥或签名私钥。

本地配置示例使用 `.env.example`，只写占位值。忽略规则只能预防误添加文件。首次公开前检查暂存区、历史提交和发布附件，发现已提交的凭据应先撤销或轮换。
