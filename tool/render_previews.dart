// 在中文 Windows 开发机生成组件文档预览。只导出画廊渲染树，不截取桌面。
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/support/gallery_host.dart';

Future<void> loadWindowsFonts() async {
  final root = Directory('${Platform.environment['WINDIR']}/Fonts');
  const families = {
    'Segoe UI': ['segoeui.ttf', 'seguisb.ttf', 'segoeuib.ttf'],
    'Segoe UI Variable Display': ['SegUIVar.ttf'],
    'Microsoft YaHei UI': ['msyh.ttc', 'msyhbd.ttc'],
    // Flutter tests on the Android target otherwise substitute the box font.
    'Roboto': ['msyh.ttc', 'msyhbd.ttc'],
  };
  for (final entry in families.entries) {
    final loader = FontLoader(entry.key);
    for (final file in entry.value) {
      loader.addFont(
        File('${root.path}/$file').readAsBytes().then(ByteData.sublistView),
      );
    }
    await loader.load();
  }
  final icons = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await icons.load();
  final brands = FontLoader('packages/font_awesome_flutter/FontAwesomeBrands')
    ..addFont(
      rootBundle.load(
        'packages/font_awesome_flutter/lib/fonts/Font-Awesome-7-Brands-Regular-400.otf',
      ),
    );
  await brands.load();
}

void main() {
  testWidgets('导出 Windows 实际控件预览', (tester) async {
    await tester.runAsync(loadWindowsFonts);
    final key = GlobalKey();
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    debugDisableShadows = false;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      debugDisableShadows = true;
    });
    await openGallery(tester, previewKey: key);

    Future<void> capture(String name) async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(key),
      );
      await tester.runAsync(() async {
        final bitmap = await boundary.toImage();
        final data = await bitmap.toByteData(format: ui.ImageByteFormat.png);
        bitmap.dispose();
        final output = File('docs/previews/$name.png');
        await output.parent.create(recursive: true);
        await output.writeAsBytes(data!.buffer.asUint8List());
      });
    }

    await capture('overview');
    await tester.tap(find.byTooltip('紫藤'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('深色'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('输入控件'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Luma UI');
    await tester.tap(find.text('说明'));
    await tester.pumpAndSettle();
    await capture('controls');
  }, skip: !Platform.isWindows);
}
