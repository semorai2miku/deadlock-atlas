# WIKI 资料

[atlas.json](atlas.json) 是已发布客户端读取的双语资料。编辑同一份 JSON 就可以更新已安装的客户端。无需发新的应用版本，也不用编辑二进制文件。

1. 在 `topics` 或 `pages` 找到条目。同步修改 `zh`、`en`，在 `sources` 更新对应 Wiki 页面的修订号和 UTC 时间。游戏内的中文名称和英文原名分别保存在 `catalog` 中。
2. 提高文件顶部的整数 `revision`。约定用日期加两位序号，例如 `2026122702`。撤回内容时用更高的版次提交更正。保持 `schema` 为 1。
3. 在仓库根目录运行 `flutter test test/atlas/wiki_edition_test.dart`。检查两种语言、引用关系、技能槽、重复编号和离线读取。
4. 只提交更新的 `wiki/atlas.json` 到 `main`。客户端会从 [GitHub 原始文件](https://raw.githubusercontent.com/semorai2miku/deadlock-atlas/main/wiki/atlas.json) 检查更新。GitHub 的缓存可能需要几分钟才会刷新。

## 内容分区

| 字段 | 内容 |
| --- | --- |
| `topics.combat`、`topics.map`、`topics.match` | 战斗、地图、对局。数组顺序决定目录顺序。固定 `id`，标题和段落可以修改 |
| `topics[].answer` 与 `zh.exercise`、`en.exercise` | 可选情境题。两种语言都要有题目 `question`、两个选项 `choices` 和解释 `reason`。答案下标为 0 或 1，两种语言的顺序相同 |
| `catalog.map` | 三路世界坐标、建筑与资源计时。坐标和时间为中英文共用，生成步骤见维护文档 |
| `pages` | 通过 `hero/72` 或游戏内部物品、技能键定位。英雄的 `traits` 保存特性，`weapon.note` 保存武器说明。两种语言的 `values` 中均用 `key` 为 `reloadDps` 的值表示含换弹秒伤 |
| `sources` | 以原页面标题为键，记录修订号 `revision` 及 `updated`。可用 `https://deadlock.wiki/index.php?oldid=修订号` 核对 |
| `catalog` | 来自 Deadlock API 的两套精简基础数据。离线时提供数值、技能、合成与名称，图片按需缓存 |

准备新安装包时，运行 `dart run tool/wiki/build.dart`，将当前资料打入 `assets/wiki/atlas.sqlite`。提取工具和格式说明见 [维护文档](../docs/wiki.md)。

## 许可

资料摘编、翻译及改写自 [The Deadlock Wiki](https://deadlock.wiki/) 贡献者，按 [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) 共享。游戏数据经 [Deadlock API](https://api.deadlock-api.com/docs/) 获取，游戏内容的权利归各自权利人所有。详见 [第三方声明](../THIRD_PARTY_NOTICES.md)。
