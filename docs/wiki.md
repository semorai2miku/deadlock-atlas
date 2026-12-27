# 双语 WIKI

客户端先打开随包的 [atlas.sqlite](../assets/wiki/atlas.sqlite) 或本机更新过的完整资料库。英雄、武器、技能、物品、合成和机制文章均可离线阅读。图片按需缓存，首次离线时用文字占位。客户端不直接抓取百科网页。

## 独立更新

[wiki/atlas.json](../wiki/atlas.json) 是日常维护的唯一发布文件，字段和示例见[编辑流程](../wiki/README.md)。修改中英文内容、来源和递增的 `revision` 后，运行下面的检查并将这份 JSON 提交到 `main`。同一结构内更新文字、文章和资料无需重发程序。

```powershell
flutter test --no-pub test/atlas/wiki_edition_test.dart
```

- 客户端启动时最多检查一次，距上次成功检查不足 6 小时则跳过。用户随时可以点击 WIKI 右上角的刷新按钮。请求固定的 [GitHub Raw 文件](https://raw.githubusercontent.com/semorai2miku/deadlock-atlas/main/wiki/atlas.json)。缓存命中时发送 ETag，收到 304 后直接复用本地内容。
- [同步器](../lib/src/app/wiki_sync.dart)限制下载为 8 MiB。[结构校验](../lib/src/atlas_storage/wiki_edition.dart)检查版本、双语字段、来源和引用。仅安装版次更高且结构兼容的内容。用更高的版次发布更正，避免旧缓存造成回滚。
- [本机资料库](../lib/src/atlas_storage/wiki_shelf.dart)在临时文件中建库并校验，成功后轮换两份 SQLite 文件。加载失败会保留可用副本或回到随包库。网络缓存、个人设置和 WIKI 独立保存。

制作新安装包前，执行 `dart run tool/wiki/build.dart`，再运行下方全量界面检查。将新生成的 `assets/wiki/atlas.sqlite` 随包提交，以支持新用户第一次离线打开。

## 三路地图

地图从 [地图坐标](https://api.deadlock-api.com/v1/assets/map) 和 [实体资料](https://api.deadlock-api.com/v1/assets/misc-entities) 生成。两份原始 JSON 保存在构建目录。检查数据后，用高于当前版次的数字重建 `catalog.map`，再生成离线库。

```powershell
New-Item -ItemType Directory -Force -Path build/field
Invoke-WebRequest https://api.deadlock-api.com/v1/assets/map -OutFile build/field/map.json
Invoke-WebRequest https://api.deadlock-api.com/v1/assets/misc-entities -OutFile build/field/misc-entities.json
$revision = (Get-Content wiki/atlas.json -Raw -Encoding utf8 | ConvertFrom-Json).revision + 1
dart run tool/wiki/map_data.dart build/field $revision
dart run tool/wiki/build.dart
flutter test --no-pub test/atlas/field_map_test.dart test/atlas/wiki_edition_test.dart
```

坐标是游戏世界平面坐标，高度单独保留。滑索使用绝对控制点，建筑位置由图标矩形换算至中心。计时器保存首次出现与间隔秒数。灵魂罐和裂隙时间取自 [灵魂罐](https://deadlock.wiki/Spirit_Urn) 与 [不稳定裂隙](https://deadlock.wiki/Unstable_Rift) 的机制说明，修订时需单独核对。营地、箱子与中首领的重生从手动标记清理后开始。

## 机制文章与赛后数据

[图文栏目](../lib/src/desk/lesson/lesson.dart)按文章的固定 `id` 匹配交互示例。英雄的 `values` 以 `key: reloadDps` 标注含换弹秒伤，单位与名称可本地化，两种语言共用同一个数值。题目和答案在资料文件里维护。更改文章后，运行 `flutter test --no-pub --dart-define=ATLAS_VERIFY_CATALOG=true test/ui/wiki_lessons_test.dart` 检查两种语言的桌面和窄窗排版。

回放按比赛单独请求 [Deadlock API 的赛后元数据](https://api.deadlock-api.com/docs/)，仅保留复盘所需的轨迹和事件。回放与本地资源计时、战术推演独立。没有公开轨迹时保留记分板和装备信息。

## 来源与署名

- [The Deadlock Wiki](https://deadlock.wiki/) 贡献者提供条目、机制说明、卡片结构与补充数值。发布文件的 `sources` 记录每页取材版本，数据库的 `sources` 表保留页面标题、版本号和时间。详情右上方可打开对应的历史版本。
- [HeroData](https://deadlock.wiki/Data:HeroData.json)、[AbilityCards](https://deadlock.wiki/Data:AbilityCards.json)、[ItemData](https://deadlock.wiki/Data:ItemData.json) 和 [ItemCards](https://deadlock.wiki/Data:ItemCards.json) 用于对应英雄编号、内部物品名、技能位、显示顺序、倍率和适用目标。
- 游戏名称和技能基础描述优先采用游戏中英文文本。机制说明根据 Wiki 条目节选、翻译、归纳和重排，译文与原文分别维护。客户端切换语言时直接读取相应字段，不会把玩家数据或正文交给翻译服务。Wiki 改编资料依 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/deed.zh-hans) 共享。分发这些资料时保留署名、来源、改动和许可信息，限非商业用途，改编后以同一许可共享。
- [Deadlock API](https://api.deadlock-api.com/docs/) 提供游戏的中文文本、属性和图标地址。游戏及其素材权利归 Valve 等相应权利人所有。Wiki 资料的许可不覆盖这些素材或应用源码。项目与 Valve、Wiki 及 API 维护者无隶属关系。

## 批量核对原始资料

只有在批量核对来源或游戏版本时才需要以下步骤。在仓库根目录使用 PowerShell 7 和已配置的 Flutter SDK。网络步骤只读，原始数据保留在忽略提交的 `build/wiki` 下。

```powershell
pwsh -File tool/wiki/fetch.ps1
pwsh -File tool/wiki/fetch_localization.ps1
git diff --no-index -- tool/wiki/zh/revisions.json build/wiki/revisions.json
```

抓取脚本每批最多 18 个标题，有请求间隔、服务器负载限制和退避。先核对修订差异和技能顺序，再编辑中文稿。每行用竖线分隔字段，机制内用斜线分隔段落。

| 文件 | 字段 |
| --- | --- |
| [heroes.txt](../tool/wiki/zh/heroes.txt) | 英雄编号、简介、按游戏顺序的四个技能说明 |
| [weapons.txt](../tool/wiki/zh/weapons.txt) | 英雄编号、主武器弹道与射击特性 |
| [innates.txt](../tool/wiki/zh/innates.txt) | 英雄编号、天生特性。按 Wiki 的 Innate 章节逐一核对，多条机制用斜杠分隔 |
| [items.txt](../tool/wiki/zh/items.txt) | 物品内部名称、机制说明 |
| [introductions.txt](../tool/wiki/zh/introductions.txt) | 物品或技能内部名称、中文接口缺少的效果介绍 |

完成校对后可重新编译中文校对库。此工具仅生成 `build/wiki/zh-base.sqlite`，不会改写发布文件。核实差异后，将需要的变更合并到 `wiki/atlas.json` 的两种语言中。

```powershell
Copy-Item -LiteralPath build/wiki/revisions.json -Destination tool/wiki/zh/revisions.json
dart run tool/wiki/compile.dart
flutter test --no-pub test/atlas/wiki_test.dart test/ui/wiki_test.dart
flutter test --no-pub --dart-define=ATLAS_VERIFY_CATALOG=true test/ui/wiki_test.dart
```

客户端数据库只读打开，按条目主键解码。网络正常时优先展示 Deadlock API 的新属性。Wiki 补充机制、近战基础值推算和缺失属性，随资料库更新。个人账号、战绩、设置与网络响应缓存使用独立的用户数据库。清理网络缓存不影响图鉴。
