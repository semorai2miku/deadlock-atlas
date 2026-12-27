import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:flutter_test/flutter_test.dart';

/// 每一项列出该目录允许直接使用的外部库。目录内部始终可以互相引用。
const _widgets = [
  'dart:ui',
  'package:flutter/',
  'package:material_ui/',
  'package:luma/src/l10n/',
];
const _language = 'package:luma/src/l10n/language.dart';
const _foundation = 'package:luma/foundation.dart';
const _allowed = {
  'foundation': <String>[],
  'appearance': [_foundation, _language],
  'desk': [
    ..._widgets,
    'package:font_awesome_flutter/font_awesome_flutter.dart',
    _foundation,
    'package:luma/luma_ui.dart',
    'package:luma/src/atlas/',
    'package:luma/src/appearance/appearance.dart',
    'package:luma/src/deadlock/',
  ],
  'atlas': [_foundation, _language],
  'deadlock': [_foundation, _language, 'package:luma/src/atlas/'],
  'storage': [_foundation, 'package:drift/'],
  'atlas_storage': [
    'dart:io',
    'package:crypto/crypto.dart',
    _language,
    'package:drift/',
    'package:sqlite3/sqlite3.dart',
    'package:luma/src/storage/database.dart',
    'package:luma/src/atlas/updates.dart',
    'package:luma/src/atlas/wiki.dart',
  ],
  'network': [
    _foundation,
    'dart:io',
    'package:dio/',
    'package:http/',
    'package:win_http/',
  ],
  'gallery': [
    ..._widgets,
    'package:luma/luma_ui.dart',
    'package:luma/src/appearance/appearance.dart',
  ],
};

Iterable<String> _imports(File file) sync* {
  final result = parseString(content: file.readAsStringSync(), path: file.path);
  for (final directive
      in result.unit.directives.whereType<NamespaceDirective>()) {
    yield directive.uri.stringValue!;
    for (final condition in directive.configurations) {
      yield condition.uri.stringValue!;
    }
  }
}

void main() {
  test('应用 UI 统一引用独立组件库，不依赖内部文件', () {
    expect(_imports(File('lib/luma_ui.dart')), [
      'package:luma_ui/luma_ui.dart',
    ]);
  });

  test('公开入口只导出本模块的文件', () {
    const names = {
      'foundation': 'foundation',
      'storage': 'storage',
      'network': 'network',
    };
    for (final entry in names.entries) {
      final file = File('lib/${entry.key}.dart');
      final imports = _imports(file);
      expect(imports, isNotEmpty);
      expect(imports, everyElement(startsWith('src/${entry.value}/')));
    }
  });

  for (final boundary in _allowed.entries) {
    test('${boundary.key} 的导入和导出遵循分层约定', () {
      final root = 'lib/src/${boundary.key}';
      final files = Directory(root)
          .listSync(recursive: true)
          .whereType<File>()
          .where(
            (file) =>
                file.path.endsWith('.dart') && !file.path.endsWith('.g.dart'),
          );
      expect(files, isNotEmpty);
      final allowed = {
        'dart:async',
        'dart:collection',
        'dart:convert',
        'dart:isolate',
        'dart:math',
        'dart:typed_data',
        'package:luma/src/${boundary.key}/',
        ...boundary.value,
      };

      for (final file in files) {
        for (final uri in _imports(file)) {
          final valid = allowed.any(
            (item) => item.endsWith('/') ? uri.startsWith(item) : uri == item,
          );
          expect(valid, isTrue, reason: '${file.path} 依赖了边界之外的 $uri');
        }
      }
    });
  }
}
