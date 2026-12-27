import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/luma_ui.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child) => MaterialApp(
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  supportedLocales: const [Locale('zh'), Locale('en')],
  locale: const Locale('zh'),
  theme: LumaTheme.build(),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('减少动效时使用静态加载标记，失败时提供可用的重试按钮', (tester) async {
    await tester.pumpWidget(
      _host(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: LumaStatus.loading(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('正在加载'), findsOneWidget);

    var retries = 0;
    await tester.pumpWidget(
      _host(LumaStatus.failure(message: '暂时无法连接', retry: () => retries++)),
    );
    await tester.tap(find.text('重试'));
    expect(retries, 1);
  });

  testWidgets('任务执行时拒绝二次提交，异常交回宿主并恢复按钮', (tester) async {
    final pending = Completer<void>();
    final failure = Exception('测试失败');
    final errors = <Object>[];
    var submissions = 0;
    await tester.pumpWidget(
      _host(
        LumaTaskButton(
          label: '执行',
          task: () {
            submissions++;
            return pending.future;
          },
          onError: (error, stack) => errors.add(error),
        ),
      ),
    );
    final button = find.byType(LumaTaskButton);
    await tester.tap(button);
    await tester.tap(button);
    await tester.pump();
    expect(find.text('处理中'), findsOneWidget);
    expect(submissions, 1);

    pending.completeError(failure);
    await tester.pumpAndSettle();
    expect(errors, [failure]);
    expect(find.text('执行'), findsOneWidget);
  });

  testWidgets('控件释放后完成的任务不会访问旧界面', (tester) async {
    final pending = Completer<void>();
    await tester.pumpWidget(
      _host(
        LumaTaskButton(
          label: '执行',
          task: () => pending.future,
          onError: (_, _) => fail('页面已关闭'),
        ),
      ),
    );
    await tester.tap(find.text('执行'));
    await tester.pumpWidget(const SizedBox.shrink());
    pending.completeError(Exception('超过页面生命周期'));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('按 ESC 等效于取消，只有确认按钮返回 true', (tester) async {
    bool? result;
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await confirmLumaAction(
                context,
                title: '确认操作',
                message: '内容',
              );
            },
            child: const Text('打开'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(result, isFalse);
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('开关行和开关本体单击只改变一次状态', (tester) async {
    var value = false;
    final changes = <bool>[];
    await tester.pumpWidget(
      _host(
        StatefulBuilder(
          builder: (context, update) => LumaSwitchTile(
            icon: Icons.motion_photos_on,
            title: '过渡动效',
            value: value,
            onChanged: (next) => update(() {
              changes.add(next);
              value = next;
            }),
          ),
        ),
      ),
    );
    await tester.tap(find.text('过渡动效'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(changes, [true, false]);
  });

  testWidgets('键盘可以聚焦图标并通过空格切换选项', (tester) async {
    var choice = 2;
    await tester.pumpWidget(
      _host(
        LumaIconChoice<int>(
          value: choice,
          options: const {
            1: (icon: Icons.light_mode, label: '浅色'),
            2: (icon: Icons.dark_mode, label: '深色'),
          },
          onChanged: (next) => choice = next,
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(choice, 1);
  });

  testWidgets('页面首次选中才构建，返回时保留输入和焦点隔离', (tester) async {
    Widget stack(int index) => _host(
      LumaPageStack(
        index: index,
        builders: [(_) => const TextField(), (_) => const Text('二')],
      ),
    );
    await tester.pumpWidget(stack(0));
    expect(find.text('二', skipOffstage: false), findsNothing);
    await tester.enterText(find.byType(TextField), '已有内容');
    await tester.pumpWidget(stack(1));
    await tester.pumpAndSettle();
    expect(find.text('二'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.pumpWidget(stack(0));
    await tester.pumpAndSettle();
    expect(find.text('已有内容'), findsOneWidget);
  });
}
