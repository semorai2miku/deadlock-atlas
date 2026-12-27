# Luma UI 组件指南

[Luma UI](https://github.com/semorai2miku/luma-ui/tree/v0.1.0) 独立发版。异锁图鉴通过 [luma_ui.dart](../lib/luma_ui.dart) 统一导入锁定版本。独立项目可直接用 `package:luma_ui/luma_ui.dart`，交互示例见[组件仓库](https://github.com/semorai2miku/luma-ui/tree/v0.1.0/example)。组件只接收普通值、Widget 和回调。按钮、输入框、滑块和选择芯片尽量沿用官方组件，通过主题统一外观。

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
| 页面框架 | [LumaShell、LumaDestination](https://github.com/semorai2miku/luma-ui/blob/v0.1.0/lib/src/adaptive_shell.dart) | 外部维护选中项。宽度小于 680 或高度小于 310 时用底栏，宽度达到 1020 时展开侧栏 |
| 标签页状态 | [LumaPageStack](https://github.com/semorai2miku/luma-ui/blob/v0.1.0/lib/src/adaptive_shell.dart) | 首次访问才挂载，按索引保留状态。适合少量固定目的地。隐藏页暂停动画和焦点，外部订阅由使用方管理 |
| 响应式内容 | [LumaColumns](https://github.com/semorai2miku/luma-ui/blob/v0.1.0/lib/src/panels.dart) | 依据父容器宽度和字号切换单列、双列。长列表应使用惰性构建的列表视图 |
| 分组与选项 | [LumaPanel、LumaGroup、LumaTile、LumaSwitchTile](https://github.com/semorai2miku/luma-ui/blob/v0.1.0/lib/src/panels.dart) | 统一标题、留白、分割线和操作区域。开关整行可点 |
| 下拉选择 | [LumaSelect](https://github.com/semorai2miku/luma-ui/blob/v0.1.0/lib/src/select.dart) | 用值、标签和回调定义选项。可传入头像、匹配函数和独立菜单宽度。菜单在上方或下方展开，只构建可见项和短缓冲区 |
| 拖动排布 | [LumaSnapGrid](https://github.com/semorai2miku/luma-ui/blob/v0.1.0/lib/src/snap_grid.dart) | 使用稳定的组件标识，外部传入分行规则、滚动控制器和行高。松手时返回候选顺序，业务页负责保存或取消 |
| 密度和响应式布局 | [LumaDensityScope](https://github.com/semorai2miku/luma-ui/blob/v0.1.0/lib/src/theme.dart)、[LumaResponsive](https://github.com/semorai2miku/luma-ui/blob/v0.1.0/lib/src/responsive.dart) | 在局部对可见元素的间距做插值。用宽度断点决定结构，避免每个像素变化都重建列表 |
| 离散范围 | [LumaRangePicker](https://github.com/semorai2miku/luma-ui/blob/v0.1.0/lib/src/range_picker.dart) | 拖动时连续跟随指针，只向外返回整数档位，松手吸附。左右端点均计入，可重合。由使用页面决定何时应用，拖动期间不联网 |
| 自适应弹窗 | [LumaDetailDialog](https://github.com/semorai2miku/luma-ui/blob/v0.1.0/lib/src/panels.dart) | 明确内容宽度，操作区保持可见。可在内容区放置根据宽度决定列数的组件 |
| 互斥选择 | [LumaIconChoice、LumaSwatches](https://github.com/semorai2miku/luma-ui/blob/v0.1.0/lib/src/controls.dart) | 选项使用稳定键，标签同时用于提示和读屏。较多选项适合改用列表 |
| 异步按钮 | [LumaTaskButton](https://github.com/semorai2miku/luma-ui/blob/v0.1.0/lib/src/controls.dart) | `task` 返回 Future。执行期间锁定按钮，失败交给 `onError`，传入 null 可禁用 |
| 内容状态 | [LumaStatus](https://github.com/semorai2miku/luma-ui/blob/v0.1.0/lib/src/status.dart) | `loading`、`empty`、`failure` 可放在页面或面板中。重试动作由宿主提供 |
| 交互反馈 | [showLumaNotice、confirmLumaAction、showLumaSheet](https://github.com/semorai2miku/luma-ui/blob/v0.1.0/lib/src/feedback.dart) | 短消息替换上一条。确认框关闭时返回 false。选择面板在窄屏支持拖动，宽屏居中显示 |

## 桌面选择与拖放

下拉选择器参考 [Windows ComboBox](https://learn.microsoft.com/en-us/windows/apps/develop/ui/controls/combo-box) 的单选和键盘操作，用 Flutter 的 [RawMenuAnchor](https://api.flutter.dev/flutter/widgets/RawMenuAnchor-class.html) 定位弹层。菜单最多同时展示七行。向上或向下移动约 5 个逻辑像素，同时改变不透明度。打开耗时 135 毫秒，收起耗时 85 毫秒，关闭过渡动画时直接显示或隐藏。箭头移动，回车确认，Esc 放弃。传入匹配函数后可以输入关键词筛选。

[首页编辑器](../lib/src/desk/dashboard_editor.dart)在同一棵组件树内切换编辑状态。拖动开始时记录格子坐标，预览移动期间保持命中区域稳定。其他卡片用 195 毫秒让位，靠近上下边缘会滚动。卡片内容和位置分开更新，指针移动不触发重新查询。草稿内可以连续调整多张卡片，保存时统一写入。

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
