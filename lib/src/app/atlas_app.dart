import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/app/appearance_controller.dart';
import 'package:luma/src/app/providers.dart';
import 'package:luma/src/app/steam_account.dart';
import 'package:luma/src/app/windows_viewport.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/updates.dart';
import 'package:luma/src/atlas_storage/update_journal.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/update_feed.dart';
import 'package:luma/src/desk/journal_controller.dart';
import 'package:luma/src/desk/motion.dart';
import 'package:luma/src/desk/shell.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

final atlasProvider = Provider<AtlasState>((ref) {
  final state = AtlasState(
    api: DeadlockApi(ref.watch(resourceCacheProvider)),
    updates: JournalController(
      DriftJournal(ref.watch(databaseProvider)),
      UpdateFeed(
        ref.watch(documentClientProvider),
        legacy: ref.watch(resourceCacheProvider),
      ),
    ),
    local: LocalLibrary(DriftPreferences(ref.watch(databaseProvider))),
    detectAccount: detectSteamAccount,
    openArticle: (uri) async =>
        GameUpdate.allowed(uri) &&
        await launchUrl(uri, mode: LaunchMode.externalApplication),
  );
  ref.onDispose(state.dispose);
  unawaited(state.start());
  return state;
});

class AtlasApp extends ConsumerWidget {
  const AtlasApp({super.key});
  static final _themes = <Brightness, ThemeData>{};

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final desk = ref.watch(atlasProvider);
    final preferences = ref.watch(appearanceProvider).value;
    final appearance = preferences?.value ?? const Appearance();
    final animate =
        appearance.animate && !MediaQuery.disableAnimationsOf(context);
    ThemeData theme(Brightness brightness) => _themes.putIfAbsent(
      brightness,
      () => LumaTheme.build(
        seed: const Color(0xFF186BD5),
        brightness: brightness,
      ),
    );
    return MaterialApp(
      title: '异锁图鉴 · Deadlock Atlas',
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      themeAnimationDuration: animate ? LumaTheme.transition : Duration.zero,
      themeMode: switch (appearance.mode) {
        AppearanceMode.system => ThemeMode.system,
        AppearanceMode.dark => ThemeMode.dark,
        AppearanceMode.light => ThemeMode.light,
      },
      builder: (context, child) => AtlasScope(
        state: desk,
        child: WindowsViewport(
          background: context.luma.canvas,
          disableAnimations: !animate,
          child: LumaDensityScope(
            compact: appearance.compact,
            child: AtlasWindowMotion(
              ready: preferences != null,
              enabled: animate,
              child: child!,
            ),
          ),
        ),
      ),
      home: AtlasShell(
        appearance: appearance,
        appearanceIssue: preferences?.issue != null,
        onAppearance: (next) =>
            unawaited(ref.read(appearanceProvider.notifier).apply(next)),
      ),
    );
  }
}
