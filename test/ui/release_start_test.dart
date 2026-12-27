import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/release.dart';
import 'package:luma/src/desk/release_controller.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';

AppRelease release(String version) => AppRelease.fromJson({
  'tag_name': 'v$version',
  'draft': false,
  'prerelease': false,
  'body':
      '## 文件\n| setup | demo |\n## 本版变化\n- 新增[资料](https://example.org)阅读。\n- 改善主题切换。\n'
      '## Changes\n* Improved switching.\n* Faster startup.',
  'assets': [
    {
      'name': 'Deadlock-Atlas-$version-Setup-x64.exe',
      'size': 100,
      'state': 'uploaded',
      'browser_download_url': 'https://example.org/executable',
    },
  ],
})!;

class _Transfer implements SetupTransfer {
  final completion = Completer<void>();
  int calls = 0;
  bool cancelled = false;

  @override
  Future<void> install(
    AppRelease release,
    void Function(double? progress) report,
  ) async {
    calls++;
    report(0.4);
    await completion.future;
  }

  @override
  void cancel() => cancelled = true;
}

void main() {
  const installed = '1.2.3';
  const current = ReleaseVersion(1, 2, 3);
  final next = release('1.2.4');
  final notice = find.byKey(const Key('release-notice'));

  test('只提取当前语言的更新要点，不解析远程页面或执行正文里的链接', () {
    expect(next.highlights(english: false), ['新增资料阅读。', '改善主题切换。']);
    expect(next.highlights(english: true), [
      'Improved switching.',
      'Faster startup.',
    ]);
  });

  test('同时检查只请求一次，手动结果优先，跳过的版本不会屏蔽后续版本', () async {
    final prefs = MemoryPreferences();
    final job = Completer<AppRelease?>();
    var calls = 0;
    final monitor = ReleaseController(prefs, () {
      calls++;
      return job.future;
    });
    final first = monitor.onStart(current);
    final manual = monitor.checkNow();
    job.complete(next);
    expect(await first, isNull);
    expect(await manual, next);
    expect(await monitor.onStart(current), isNull);
    expect(calls, 1);
    await monitor.ignore(next);
    final reopened = ReleaseController(prefs, () async => next);
    expect(await reopened.onStart(current), isNull);
    expect(await reopened.checkNow(), next);
    final later = ReleaseController(prefs, () async => release('1.2.5'));
    expect((await later.onStart(current))?.tag, 'v1.2.5');
    expect(await later.onStart(current), isNull);
  });

  test('网络异常、无发布、旧版和相同版本都保持安静', () async {
    for (final fetch in <Future<AppRelease?> Function()>[
      () async => throw TimeoutException('offline'),
      () async => null,
      () async => release('1.1.9'),
      () async => release(installed),
    ]) {
      final monitor = ReleaseController(MemoryPreferences(), fetch);
      expect(await monitor.onStart(current), isNull);
    }
  });

  Future<void> tap(WidgetTester tester, String key) async {
    final widget = find.byKey(Key(key));
    await tester.ensureVisible(widget);
    await tester.pumpAndSettle();
    await tester.tap(widget);
    await tester.pumpAndSettle();
  }

  Future<AtlasState> start(
    WidgetTester tester, {
    required Future<AppRelease?> Function() check,
    required List<Uri> opened,
    MemoryPreferences? prefs,
  }) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    return openAtlas(
      tester,
      preferences: prefs,
      installed: installed,
      checkRelease: check,
      launch: (uri) async {
        opened.add(uri);
        return true;
      },
    );
  }

  testWidgets('已安装版需手动启动更新，可取消，校验失败允许重试', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final transfers = <_Transfer>[];
    final desk = await openAtlas(
      tester,
      installed: installed,
      checkRelease: () async => next,
      setupTransfer: () {
        final job = _Transfer();
        transfers.add(job);
        return job;
      },
      launch: (url) =>
          throw StateError('An in-place update must not open a browser'),
    );
    expect(transfers, isEmpty);
    await tap(tester, 'release-update');
    expect(transfers.single.calls, 1);
    expect(find.byKey(const Key('setup-progress')), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(transfers.single.cancelled, isTrue);
    transfers.single.completion.complete();
    desk.select(Section.about);
    await tester.pumpAndSettle();
    await tap(tester, 'about-check');
    await tap(tester, 'release-update');
    transfers.last.completion.completeError(SetupFailure.invalid);
    await tester.pumpAndSettle();
    expect(find.textContaining('校验失败'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    transfers.last.completion.complete();
    await tester.pumpAndSettle();
    expect(transfers.length, 3);
    expect(find.byKey(const Key('setup-progress')), findsNothing);
  });

  testWidgets('启动只检查一次，忽略后写入本地，手动检查依然可用', (tester) async {
    var calls = 0;
    final prefs = MemoryPreferences();
    final links = <Uri>[];
    final desk = await start(
      tester,
      prefs: prefs,
      opened: links,
      check: () async {
        calls++;
        return next;
      },
    );
    expect(notice, findsOneWidget);
    expect(find.text('新增资料阅读。'), findsOneWidget);
    expect(links, isEmpty);
    await tap(tester, 'ignore-release');
    expect(notice, findsNothing);
    expect(await prefs.read(ReleaseController.ignoredKey), '1.2.4');
    desk.select(Section.about);
    await tester.pumpAndSettle();
    expect(calls, 1);
    await tap(tester, 'about-check');
    expect(calls, 2);
    expect(find.byKey(const Key('release-update')), findsOneWidget);
    expect(find.text('下载 ZIP'), findsNothing);
    expect(links, isEmpty);
  });

  testWidgets('稍后提醒不记为忽略，离开并返回首页不再重复弹出', (tester) async {
    final prefs = MemoryPreferences();
    final links = <Uri>[];
    final desk = await start(
      tester,
      prefs: prefs,
      opened: links,
      check: () async => next,
    );
    await tap(tester, 'release-later');
    desk.select(Section.settings);
    await tester.pumpAndSettle();
    desk.select(Section.home);
    await tester.pumpAndSettle();
    expect(notice, findsNothing);
    expect(await prefs.read(ReleaseController.ignoredKey), isNull);
    expect(links, isEmpty);
  });

  testWidgets('窄窗口高字号也只在确定更新后交给浏览器，地址只由版本号构造', (tester) async {
    final links = <Uri>[];
    await start(tester, opened: links, check: () async => next);
    tester.view.physicalSize = const Size(340, 380);
    tester.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(links, isEmpty);
    await tap(tester, 'release-update');
    expect(links, [next.download(ReleaseFile.setup)]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('启动结果不覆盖现有对话框，缺少附件信息时更新只打开发行页', (tester) async {
    final job = Completer<AppRelease?>();
    final links = <Uri>[];
    await start(tester, opened: links, check: () => job.future);
    final context = tester.element(find.byKey(const Key('edit-home')));
    unawaited(
      showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          actions: [
            TextButton(
              key: const Key('other-dialog'),
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    job.complete(AppRelease.fromPage(next.page));
    await tester.pumpAndSettle();
    expect(notice, findsNothing);
    await tap(tester, 'other-dialog');
    expect(notice, findsOneWidget);
    await tap(tester, 'release-update');
    expect(links, [next.page]);
  });
}
