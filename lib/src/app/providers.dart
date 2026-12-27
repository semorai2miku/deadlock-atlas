import 'dart:async';
import 'dart:io';

import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luma/foundation.dart';
import 'package:luma/network.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/appearance/local_appearance.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/atlas_storage/wiki_archive.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/storage.dart';
import 'package:path_provider/path_provider.dart';

/// 组合根拥有连接生命周期，单元测试可替换任意边界。
final databaseProvider = Provider<LumaDatabase>((ref) {
  final db = LumaDatabase(
    driftDatabase(
      name: 'luma',
      native: const DriftNativeOptions(
        databaseDirectory: getApplicationSupportDirectory,
      ),
    ),
  );
  ref.onDispose(() => unawaited(db.close()));
  return db;
});

final appearanceRepositoryProvider = Provider<AppearanceRepository>((ref) {
  return LocalAppearance(DriftPreferences(ref.watch(databaseProvider)));
});

/// Windows 运行器直接映射发行包内的 SQLite 文件，不复制到用户资料目录。
final wikiProvider = Provider<WikiBook?>((ref) {
  if (!Platform.isWindows) return null;
  final path = File(Platform.resolvedExecutable).parent.uri
      .resolve('data/flutter_assets/assets/wiki/atlas.sqlite');
  final book = WikiArchive.open(path.toFilePath());
  if (book != null) ref.onDispose(book.close);
  return book;
});

/// 延迟创建。组件画廊不读取该 provider，因此启动时没有网络请求。
final publicJsonProvider = Provider<DioDocumentClient>((ref) {
  final client = DioDocumentClient();
  ref.onDispose(client.close);
  return client;
});

final documentClientProvider = Provider<DocumentClient>((ref) {
  final thumbnails = ThumbnailClient(
    GameDocuments(ref.watch(publicJsonProvider)),
  );
  ref.onDispose(thumbnails.close);
  return thumbnails;
});

final resourceCacheProvider = Provider<ResourceCache>(
  (ref) => ResourceCache(
    DriftDocuments(ref.watch(databaseProvider)),
    ref.watch(documentClientProvider),
  ),
);
