import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';

const _channel = MethodChannel('dev.semorai.luma/desktop');

void main() {
  late List<MethodCall> calls;

  Future<AtlasState> launch(WidgetTester tester) async {
    calls = [];
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(_channel, null);
      debugDefaultTargetPlatformOverride = null;
    });
    return openAtlas(tester);
  }

  Future<void> send(
    WidgetTester tester,
    int id, {
    bool cancel = false,
    bool removal = false,
  }) async {
    unawaited(
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        _channel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall(
            cancel
                ? 'withdrawMaintenance'
                : removal
                ? 'prepareRemoval'
                : 'prepareMaintenance',
            id,
          ),
        ),
        (_) {},
      ),
    );
    await tester.pumpAndSettle();
  }

  bool received(String name, int id) =>
      calls.any((call) => call.method == name && call.arguments == id);

  Future<void> tap(WidgetTester tester, Finder widget) async {
    await tester.tap(widget);
    await tester.pumpAndSettle();
  }

  testWidgets('普通安装请求直接退出，不唤起托盘窗口，也不修改关闭偏好', (tester) async {
    final desk = await launch(tester);
    calls.clear();
    await send(tester, 1);
    expect(received('maintenanceReady', 1), isTrue);
    expect(
      calls.where((call) => ['restore', 'closeAction'].contains(call.method)),
      isEmpty,
    );
    expect(find.byType(AlertDialog), findsNothing);
    desk.exitChecks.add(() => ExitSafety.busy);
    await send(tester, 2);
    expect(received('maintenanceRefused', 2), isTrue);
    expect(received('maintenanceReady', 2), isFalse);
  });

  testWidgets('卸载确认后等待写入，不唤起托盘也不重复询问草稿', (tester) async {
    final desk = await launch(tester);
    var saving = true;
    desk.exitChecks.add(() => saving ? ExitSafety.busy : ExitSafety.unsaved);
    calls.clear();
    await send(tester, 8, removal: true);
    expect(received('maintenanceReady', 8), isFalse);
    saving = false;
    await tester.pump(const Duration(milliseconds: 150));
    expect(received('maintenanceReady', 8), isTrue);
    expect(find.byType(AlertDialog), findsNothing);
    expect(calls.where((v) => v.method == 'restore'), isEmpty);
    saving = true;
    await send(tester, 9, removal: true);
    await send(tester, 9, cancel: true);
    await tester.pump(const Duration(milliseconds: 150));
    expect(received('maintenanceReady', 9), isFalse);
    expect(received('maintenanceRefused', 9), isTrue);
  });

  testWidgets('首页编辑没有改动时直接退出，有改动时支持继续编辑和安装超时撤回', (tester) async {
    final desk = await launch(tester);
    await tap(tester, find.byKey(const Key('edit-home')));
    await send(tester, 3);
    expect(received('maintenanceReady', 3), isTrue);
    await tap(tester, find.byTooltip('改为并排').first);
    desk.select(Section.settings);
    await tester.pumpAndSettle();
    await send(tester, 4);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(calls.where((v) => v.method == 'restore'), hasLength(1));
    expect(received('maintenanceReady', 4), isFalse);
    await tap(tester, find.text('继续编辑'));
    expect(received('maintenanceRefused', 4), isTrue);
    await send(tester, 5);
    await send(tester, 5, cancel: true);
    expect(find.byType(AlertDialog), findsNothing);
    expect(received('maintenanceReady', 5), isFalse);
    desk.select(Section.home);
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const Key('save-home')));
    await send(tester, 6);
    expect(received('maintenanceReady', 6), isTrue);
  });

  testWidgets('出装副本修改后只在明确同意时允许安装程序关闭', (tester) async {
    final desk = await launch(tester);
    await desk.change(
      (l) => l.put(
        const SavedGuide(1, 1, 'Mine', '', [
          GuideSection('First', [2], ''),
        ]),
      ),
    );
    desk.showSavedGuides();
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const ValueKey('stored-true-1-1')));
    await tester.enterText(find.byKey(const Key('guide-name')), 'Changed');
    await tester.pumpAndSettle();
    await send(tester, 7);
    expect(received('maintenanceReady', 7), isFalse);
    await tap(tester, find.text('放弃修改并退出'));
    expect(received('maintenanceReady', 7), isTrue);
    expect(desk.library.guides.single.name, 'Mine');
  });
}
