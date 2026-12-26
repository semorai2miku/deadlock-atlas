// 手动导出独立渲染树。示例玩家和比赛不使用本机账号，默认不联网。
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../test/support/atlas_host.dart';
import 'render_previews.dart' show loadWindowsFonts;

void main() {
  testWidgets('Windows 首版界面快照', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    debugDisableShadows = false;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      debugDisableShadows = true;
    });
    await tester.runAsync(loadWindowsFonts);
    final key = GlobalKey();
    final documents = MemoryDocuments();
    final icons = File('build/preview-icons.json');
    if (icons.existsSync()) {
      final source =
          jsonDecode(icons.readAsStringSync()) as Map<String, dynamic>;
      final now = DateTime.now().toUtc();
      for (final entry in source.entries) {
        documents.values[entry.key] = CachedDocument(
          body: entry.value as String,
          checkedAt: now,
          expiresAt: now.add(const Duration(hours: 1)),
          lifetime: const Duration(hours: 1),
        );
      }
    }
    final desk = await openAtlas(tester, key: key, documents: documents);
    Future<void> shot(String name) async {
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await tester.pumpAndSettle();
      final box = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
      await tester.runAsync(() async {
        final image = await box.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        final file = File('build/atlas-previews/$name.png');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes!.buffer.asUint8List());
      });
      expect(tester.takeException(), isNull, reason: name);
    }

    await shot('welcome');
    desk.select(Section.matches);
    await shot('search');
    desk.select(Section.profile);
    await shot('connect');
    await desk.change((l) => l.link(42));
    await shot('profile');
    desk.select(Section.home);
    await shot('home');
    await tester.tap(find.byKey(const Key('edit-home')));
    await shot('customize');
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    desk.viewPlayer(42);
    await shot('matches');
    await tester.tap(find.byKey(const Key('match-100024')));
    await shot('match');
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    desk.select(Section.profile);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('切换到深色'));
    await shot('dark');
    await tester.tap(find.byKey(const Key('sidebar-toggle')));
    await shot('collapsed');
    await tester.tap(find.byKey(const Key('filter-mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('天梯').hitTestable().first);
    await shot('filtered');
    await tester.tap(find.byKey(const Key('sidebar-toggle')));
    await tester.pumpAndSettle();
    desk.select(Section.stats);
    await shot('stats');
    desk.select(Section.updates);
    await shot('updates');
    desk.select(Section.catalog);
    await shot('catalog');
    desk.select(Section.settings);
    await shot('settings');
  }, skip: !Platform.isWindows);
}
