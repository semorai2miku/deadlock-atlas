// 手动执行 flutter test tool/generate_icons.dart，正常测试不改动资源文件。
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:luma/luma_ui.dart';
import 'package:luma/src/gallery/identity.dart';

void main() {
  test('只生成移动端组件画廊图标，保留 Windows 专用多尺寸图标', () async {
    const android = {
      'mdpi': 48,
      'hdpi': 72,
      'xhdpi': 96,
      'xxhdpi': 144,
      'xxxhdpi': 192,
    };
    for (final entry in android.entries) {
      final file = File(
        'android/app/src/main/res/mipmap-${entry.key}/ic_launcher.png',
      );
      file.writeAsBytesSync(image.encodePng(await _render(entry.value)));
    }

    const catalog = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
    final metadata = jsonDecode(
      File('$catalog/Contents.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final written = <String>{};
    for (final entry
        in (metadata['images'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      final filename = entry['filename'] as String;
      if (!written.add(filename)) continue;
      final points = double.parse((entry['size'] as String).split('x').first);
      final scale = int.parse((entry['scale'] as String).split('x').first);
      final icon = await _render((points * scale).round(), square: true);
      File('$catalog/$filename')
          .writeAsBytesSync(image.encodePng(icon.convert(numChannels: 3)));
    }
  });
}

Future<image.Image> _render(int pixels, {bool square = false}) async {
  final recorder = PictureRecorder();
  final painter = LumaMarkPainter(LumaTheme.defaultSeed, square: square);
  painter.paint(Canvas(recorder), Size.square(pixels.toDouble()));
  final picture = recorder.endRecording();
  final result = await picture.toImage(pixels, pixels);
  picture.dispose();
  final bytes = await result.toByteData(
    format: ImageByteFormat.rawStraightRgba,
  );
  result.dispose();
  return image.Image.fromBytes(
    width: pixels,
    height: pixels,
    bytes: bytes!.buffer,
    numChannels: 4,
  );
}
