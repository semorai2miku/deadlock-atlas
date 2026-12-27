# 异锁图鉴 · Android

[下载 0.7.4 通用 APK](https://github.com/semorai2miku/deadlock-atlas/releases/download/v0.7.4/Deadlock-Atlas-0.7.4-android.apk) · [文件校验值](https://github.com/semorai2miku/deadlock-atlas/releases/download/v0.7.4/SHA256SUMS.txt)

适用于 Android 7.0 及以上版本。一个 APK 包含 arm64-v8a、armeabi-v7a 和 x86_64。首次打开时，中文系统使用简体中文，其他语言使用 English。可在「更多 → 设置 → 通用」切换。

| 玩家战绩 | 底部导航 | 社区出装 |
| --- | --- | --- |
| ![战绩示例](previews/atlas-android-profile.png) | ![底栏编辑](previews/atlas-android-navigation.png) | ![出装示例](previews/atlas-android-builds.png) |

预览使用演示数据。

## 手机上使用

- 在「我的」手动关联好友代码、Steam ID 或主页链接。无需输入 Steam 密码。没有公开战绩时，仍可查看账号、刷新或更换账号。
- 在[首页编辑](previews/atlas-android-home-edit.png)中，上下滑动卡片浏览页面，拖动右上角的六点手柄调整顺序，点勾保存。安卓首页使用单列布局。
- 在悬浮底栏上左右滑动，松手进入高亮的页面。也可以直接点图标。底栏以外的功能都在「更多」。战绩、排行和社区出装的翻页按钮浮在列表上方，可从按钮两侧继续滑动，[最后一条会停在按钮上方](previews/atlas-android-history-end.png)。
- 进入「更多 → 设置 → 通用 → 底部导航」。首页和更多固定在两端，中间保留 1 至 3 个常用页面。拖动两个入口可交换位置，把下方页面拖到上方可替换。点减号移除，有空位时点按下方页面即可添加。位置已满时，先选中要替换的位置，再点下方页面。松手或点按后立即保存，右上角可恢复默认。
- 平板和宽屏横向布局使用侧栏。系统返回键会先收起当前详情、弹层或编辑状态。
- 社区出装支持复制 ID、收藏原作和保存可编辑副本。手机不识别本机 Steam，不写入游戏文件，不提供桌面托盘、置顶或战术地图复制。
- 战绩和统计首次获取需要网络。WIKI 正文和基础数据随包提供。本机账号、收藏和偏好与 Windows 分开保存。

## 覆盖安装

本次修订沿用 0.7.4，已安装同版本时不会弹出更新提示。重新下载上方的 APK，按系统提示覆盖安装即可。

启动时会检查 GitHub 正式版，发现新版可以忽略、稍后提醒或更新。也可从「关于」手动检查。确认后通过浏览器下载 APK，打开文件并在 Android 系统安装界面确认更新。应用不申请安装其他应用的权限。

请直接安装新版，保留原来的应用和存储。卸载或清除应用存储会删除本机数据。遇到签名不一致或版本过旧的提示，请先检查安装包来源和版本。

| 发布标识 | 值 |
| --- | --- |
| 应用 ID | `dev.semorai.deadlockatlas` |
| 首版 | `versionName 0.7.4`，`versionCode 11` |
| 签名证书 SHA-256 | `35d1866df7fe3ca578aee7e9c10ffbcd7a69b76590d00ef2981e83c37bb3e784` |

签名证书指纹可用 Android SDK 的 `apksigner verify --print-certs 文件名.apk` 核对。每次构建的文件摘要见该版本的 `SHA256SUMS.txt`。调试包使用 `.debug` 后缀，与正式版分开安装。

## 构建与校验

Flutter、Dart 与依赖锁定方式见[工程说明](../README.md#运行)。在 Windows 安装 Android SDK、Build Tools 35 或更高版本及适用的 JDK，设置 `ANDROID_HOME`。先执行 `flutter pub get --enforce-lockfile`。

```powershell
pwsh -File tool/package_android.ps1
pwsh -File tool/package_android.ps1 -VerifyOnly
```

[发布脚本](../tool/package_android.ps1)检查签名、应用 ID、版本、调试标记、安装权限、CPU 架构和 16 KB 对齐。结果在 `build/installer`。Windows 和 Android 版本来自同一份 `pubspec.yaml`。后续正式版递增构建号并沿用现有签名，避免 Android 拒绝覆盖。

- 正式签名由发布者离线管理。本机脚本从 Windows 用户专属目录读取 PKCS#12 和 DPAPI 保护的口令。升级时不要重新生成密钥。备份需包含密钥和可在另一台机器上恢复的口令，单独复制 DPAPI 文件无法作为跨机备份。
- 其他构建环境可通过受保护的环境变量提供 `ATLAS_KEYSTORE`、`ATLAS_KEY_ALIAS`、`ATLAS_KEY_PASSWORD`，要求密钥与密钥库口令相同。私钥和口令禁止提交到仓库或发布为附件。
- 自行分发请使用独立的应用 ID、签名与指纹，并调整更新来源。开发调试可直接用 `flutter run`。

首版在隔离模拟器上从同签名的内部低版本包执行覆盖安装，核对应用 ID、首次安装时间、账号、出装和外观偏好。该低版本包只用于测试。每次发布还需检查系统返回、触控、横竖屏和更新跳转。参见 [Android 应用签名](https://developer.android.com/studio/publish/app-signing)和 [Flutter Android 发布流程](https://docs.flutter.dev/deployment/android)。
