import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/release.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';

AppRelease _release(String version) => AppRelease.fromJson({
  'tag_name': 'v$version',
  'draft': false,
  'prerelease': false,
  'assets': [
    for (final suffix in ['Setup-x64.exe', 'windows-x64.zip', 'android.apk'])
      {
        'name': 'Deadlock-Atlas-$version-$suffix',
        'size': 10,
        'state': 'uploaded',
      },
  ],
})!;

void main() {
  testWidgets('四个外链与 QQ 复制互相独立，打开关于时不自动检查', (tester) async {
    final opened = <Uri>[];
    var checks = 0;
    final desk = await openAtlas(
      tester,
      launch: (uri) async {
        opened.add(uri);
        return true;
      },
      checkRelease: () async {
        checks++;
        return null;
      },
    );
    desk.select(Section.about);
    await tester.pumpAndSettle();
    expect(checks, 0);
    for (final key in ['github', 'bilibili', 'project', 'components']) {
      await tester.tap(find.byKey(Key('about-$key')));
      await tester.pumpAndSettle();
    }
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.tap(find.byKey(const Key('about-qq')));
    await tester.pumpAndSettle();
    expect(copied, '2503691917');
    expect(opened.map((u) => u.toString()), [
      'https://github.com/semorai2miku',
      'https://space.bilibili.com/1497758558',
      'https://github.com/semorai2miku/deadlock-atlas',
      'https://github.com/semorai2miku/luma-ui',
    ]);
    expect(checks, 0);
    await tester.tap(find.byKey(const Key('about-check')));
    await tester.pumpAndSettle();
    expect(checks, 1);
    expect(find.text('尚未发布正式版'), findsOneWidget);
    for (final size in [
      const Size(380, 620),
      const Size(620, 400),
      const Size(1040, 720),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    '确认更新后只提供当前平台的安装包，客户端不显示 ZIP',
    (tester) async {
      final opened = <Uri>[];
      final release = _release('20.5.10');
      final desk = await openAtlas(
        tester,
        launch: (uri) async {
          opened.add(uri);
          return true;
        },
        checkRelease: () async => release,
      );
      desk.select(Section.about);
      await tester.pumpAndSettle();
      Future<void> check() async {
        await tester.tap(find.byKey(const Key('about-check')));
        await tester.pumpAndSettle();
        expect(find.textContaining('v20.5.10'), findsWidgets);
      }

      await check();
      expect(opened, isEmpty);
      final android =
          Theme.of(tester.element(find.byType(AlertDialog))).platform ==
          TargetPlatform.android;
      expect(find.text('下载 ZIP'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('release-update')),
          matching: find.text(android ? '下载 APK' : '更新'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('release-update')));
      await tester.pumpAndSettle();
      expect(
        opened.last,
        release.download(android ? ReleaseFile.android : ReleaseFile.setup),
      );
      await check();
      await tester.tap(find.text('查看发布页'));
      await tester.pumpAndSettle();
      expect(opened.last, release.page);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.windows,
      TargetPlatform.android,
    }),
  );

  testWidgets('离开页面后已发出的检查不会弹窗遮挡新页面', (tester) async {
    final pending = Completer<AppRelease?>();
    var calls = 0;
    final desk = await openAtlas(
      tester,
      checkRelease: () {
        calls++;
        return pending.future;
      },
    );
    desk.select(Section.about);
    await tester.pumpAndSettle();
    final button = find.byKey(const Key('about-check'));
    await tester.tap(button);
    await tester.pump();
    await tester.tap(button);
    desk.select(Section.home);
    pending.complete(_release('20.2.5'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
