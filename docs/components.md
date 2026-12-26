# Luma UI 组件指南

自有代码通过 [luma_ui.dart](../lib/luma_ui.dart) 暴露。组件只接收普通值、Widget 和回调。按钮、输入框、滑块和选择芯片尽量沿用官方组件，通过主题统一外观。

## 最小接入

```dart
import 'package:luma/luma_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  runApp(MaterialApp(
    theme: LumaTheme.build(),
    darkTheme: LumaTheme.build(brightness: Brightness.dark),
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
    home: const Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: LumaPanel(
            title: '预览',
            child: LumaStatus.empty(),
          ),
        ),
      ),
    ),
  ));
}
```

在 `MaterialApp` 以下的上下文读取 `context.colors`、`context.type` 和 `context.luma`。自定义效果先看 `context.reduceMotion`。主题必须包含 `LumaTokens`，使用 `LumaTheme.build` 即可安装。

## 组件选择

| 需求 | 入口 | 注意事项 |
| --- | --- | --- |
| 页面框架 | [LumaShell、LumaDestination](../lib/src/ui/adaptive_shell.dart) | 外部维护选中项。宽度小于 680 或高度小于 310 时用底栏，宽度达到 1020 时展开侧栏 |
| 标签页状态 | [LumaPageStack](../lib/src/ui/adaptive_shell.dart) | 首次访问才挂载，按索引保留状态。适合少量固定目的地。隐藏页暂停动画和焦点，外部订阅由使用方管理 |
| 响应式内容 | [LumaColumns](../lib/src/ui/panels.dart) | 依据父容器宽度和字号切换单列、双列。长列表应使用惰性构建的列表视图 |
| 分组与选项 | [LumaPanel、LumaGroup、LumaTile、LumaSwitchTile](../lib/src/ui/panels.dart) | 统一标题、留白、分割线和操作区域。开关整行可点 |
| 离散范围 | [LumaRangePicker](../lib/src/ui/range_picker.dart) | 左右端点均计入，可重合。传入选项个数、下标和标签函数，使用页面决定何时应用。选择过程中不直接联网 |
| 自适应弹窗 | [LumaDetailDialog](../lib/src/ui/panels.dart) | 明确内容宽度，操作区保持可见。可在内容区放置根据宽度决定列数的组件 |
| 互斥选择 | [LumaIconChoice、LumaSwatches](../lib/src/ui/controls.dart) | 选项使用稳定键，标签同时用于提示和读屏。较多选项适合改用列表 |
| 异步按钮 | [LumaTaskButton](../lib/src/ui/controls.dart) | `task` 返回 Future。执行期间锁定按钮，失败交给 `onError`，传入 null 可禁用 |
| 内容状态 | [LumaStatus](../lib/src/ui/status.dart) | `loading`、`empty`、`failure` 可放在页面或面板中。重试动作由宿主提供 |
| 交互反馈 | [showLumaNotice、confirmLumaAction、showLumaSheet](../lib/src/ui/feedback.dart) | 短消息替换上一条。确认框关闭时返回 false。选择面板在窄屏支持拖动，宽屏居中显示 |

## 弹层返回值

```dart
Future<void> choose(BuildContext context) async {
  final result = await showLumaSheet<String>(
    context,
    title: '选择样式',
    builder: (overlay) => LumaTile(
      title: '简洁',
      icon: Icons.check_circle_outline,
      onTap: () => Navigator.of(overlay).pop('简洁'),
    ),
  );
  if (context.mounted && result != null) {
    showLumaNotice(context, '已选择$result');
  }
}
```

界面销毁后不能沿用旧的 `BuildContext`。异步成功、失败和返回值回调都应遵守这一点。可运行示例在[反馈演示](../lib/src/gallery/samples.dart)中。

## 视觉回归

- `flutter test test/ui` 覆盖键盘、读屏标签、点击区域、对比度、小屏大字体、横竖屏和页面状态。
- `flutter test tool/render_previews.dart` 在 Windows 读取本机系统字体并渲染桌面预览。字体文件不会加入客户端或仓库。手机图片来自单独的 Android 模拟器。
- `flutter test tool/generate_icons.dart` 从 [LumaMarkPainter](../lib/src/gallery/identity.dart) 重新生成 Windows、Android 和 iOS 图标。仅在标记变动时执行。

这些输出工具与日常测试分开，普通 `flutter test` 不会改写图标和文档。
