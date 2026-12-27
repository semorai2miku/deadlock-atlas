import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luma/foundation.dart';
import 'package:luma/network.dart';
import 'package:luma/src/app/windows_desktop.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/appearance/local_appearance.dart';
import 'package:luma/src/atlas_storage/wiki_shelf.dart';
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
  return LocalAppearance(
    DriftPreferences(ref.watch(databaseProvider)),
    initialLanguage: Platform.isAndroid
        ? () async => PlatformDispatcher.instance.locale.languageCode == 'zh'
              ? AppLanguage.zh
              : AppLanguage.en
        : WindowsDesktop.installLanguage,
  );
});

/// Windows directly reads the packaged SQLite. On platforms with a compressed
/// asset bundle, materialize just this file in the disposable application cache.
WikiShelf createWikiShelf() {
  const asset = 'assets/wiki/atlas.sqlite';
  if (Platform.isWindows) {
    final path = File(Platform.resolvedExecutable).parent.uri
        .resolve('data/flutter_assets/$asset');
    return WikiShelf(
      getApplicationSupportDirectory,
      bundled: path.toFilePath(),
    );
  }
  return WikiShelf(
    getApplicationSupportDirectory,
    extract: () async {
      final cache = await getTemporaryDirectory();
      final file = File(
        '${cache.path}/atlas-wiki-${appBuildName ?? "dev"}.sqlite',
      );
      if (appBuildName == null || !await file.exists()) {
        final bytes = await rootBundle.load(asset);
        final staged = File('${file.path}.tmp');
        await staged.writeAsBytes(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
          flush: true,
        );
        await staged.rename(file.path);
      }
      return file.path;
    },
  );
}

/// 延迟创建。组件画廊不读取该 provider，因此启动时没有网络请求。
final publicJsonProvider = Provider<DioDocumentClient>((ref) {
  final client = DioDocumentClient();
  ref.onDispose(client.close);
  return client;
});

final documentClientProvider = Provider<DocumentClient>((ref) {
  final thumbnails = ThumbnailClient(
    GameDocuments(ref.watch(publicJsonProvider)),
    mapImage: DeadlockApi.streetMap,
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
