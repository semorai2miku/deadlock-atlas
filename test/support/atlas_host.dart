import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/app/atlas_app.dart';
import 'package:luma/src/app/providers.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/private_build.dart';
import 'package:luma/src/atlas/release.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/update_feed.dart';
import 'package:luma/src/desk/journal_controller.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import 'gallery_host.dart';
import 'sample_feeds.dart';

export 'sample_feeds.dart';

Future<AtlasState> openAtlas(
  WidgetTester tester, {
  Key? key,
  Size size = const Size(1180, 800),
  MemoryPreferences? preferences,
  MemoryDocuments? documents,
  MemoryJournal? archive,
  TestAppearanceRepository? appearance,
  SampleFeeds? sample,
  WikiBook? wiki,
  DraftGateway? drafts,
  Future<int?> Function()? detect,
  Future<AppRelease?> Function()? checkRelease,
  SetupTransfer Function()? setupTransfer,
  bool supportsSteam = true,
  String? installed,
  Future<WikiCheck> Function()? checkWiki,
  Future<bool> Function(Uri)? launch,
  Future<bool> Function(ui.Image)? copyImage,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final service = GameDocuments(sample ?? SampleFeeds());
  final desk = AtlasState(
    api: DeadlockApi(
      ResourceCache(documents ?? MemoryDocuments(), service),
      wiki: wiki,
    ),
    updates: JournalController(archive ?? MemoryJournal(), UpdateFeed(service)),
    local: LocalLibrary(preferences ?? MemoryPreferences()),
    drafts: drafts,
    detectAccount: supportsSteam ? detect ?? () async => 42 : null,
    setupTransfer: setupTransfer,
    checkRelease: checkRelease,
    checkWiki: checkWiki,
    openArticle: launch,
    copyImage: copyImage,
  );
  addTearDown(desk.dispose);
  await desk.start();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: ProviderScope(
        overrides: [
          appearanceRepositoryProvider.overrideWithValue(
            appearance ?? TestAppearanceRepository(),
          ),
          atlasProvider.overrideWithValue(desk),
        ],
        child: AtlasApp(installed: installed),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return desk;
}
