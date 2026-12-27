# 中文图鉴

Windows 发行版内置 [atlas.sqlite](../assets/wiki/atlas.sqlite)。在没有历史缓存的电脑上，也能离线查看英雄、技能、物品、合成关系和属性。图片通过 Deadlock API 按需取得，未缓存的图片在断网时显示文字占位。应用启动和打开详情页都不会抓取 Wiki。

## 来源与署名

- [The Deadlock Wiki](https://deadlock.wiki/) 贡献者提供条目、机制说明、卡片结构与补充数值。英雄参考[比利](https://deadlock.wiki/Billy)，物品参考[跳弹射击](https://deadlock.wiki/Ricochet)。[修订清单](../tool/wiki/zh/revisions.json)记录取材版本，数据库的 `sources` 表保留页面标题、版本号和时间。详情右上方可打开对应的历史版本。
- [HeroData](https://deadlock.wiki/Data:HeroData.json)、[AbilityCards](https://deadlock.wiki/Data:AbilityCards.json)、[ItemData](https://deadlock.wiki/Data:ItemData.json) 和 [ItemCards](https://deadlock.wiki/Data:ItemCards.json) 用于对应英雄编号、内部物品名、技能位、显示顺序、倍率和适用目标。
- [中文稿](../tool/wiki/zh/)对条目做了节选、翻译、归纳与重排。源自 Wiki 的改编资料依 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/deed.zh-hans) 共享。分发这些资料时需保留署名、来源、改动和许可信息，限非商业用途，改编后以同一许可共享。
- [Deadlock API](https://api.deadlock-api.com/docs/) 提供游戏的中文文本、属性和图标地址。游戏及其素材权利归 Valve 等相应权利人所有。Wiki 资料的许可不覆盖这些素材或应用源码。项目与 Valve、Wiki 及 API 维护者无隶属关系。

## 更新资料

在仓库根目录使用 PowerShell 7 和已配置的 Flutter SDK。发行时手动更新，网络步骤只读，原始数据保留在忽略提交的 `build/wiki` 下。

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

完成校对后再应用新修订并生成数据库。编译器校验内部编号、技能顺序、中文覆盖、引用关系与 SQLite 完整性，成功后才替换随包文件。

```powershell
Copy-Item -LiteralPath build/wiki/revisions.json -Destination tool/wiki/zh/revisions.json
dart run tool/wiki/compile.dart
flutter test --no-pub test/atlas/wiki_test.dart test/ui/wiki_test.dart
flutter test --no-pub --dart-define=ATLAS_VERIFY_CATALOG=true test/ui/wiki_test.dart
```

数据库只读打开，按条目主键解码。网络正常时优先展示 Deadlock API 的新属性。Wiki 补充机制、近战基础值推算和缺失属性，随资料库更新。个人账号、战绩、设置与网络响应缓存使用独立的用户数据库。清理网络缓存不影响图鉴。
