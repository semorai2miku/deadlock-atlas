import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/app/appearance_controller.dart';
import 'package:luma/src/app/providers.dart';
import 'package:luma/src/app/steam_account.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/updates.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/desk/motion.dart';
import 'package:luma/src/desk/shell.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

final atlasProvider = Provider<AtlasState>((ref) {
  final state = AtlasState(
    api: DeadlockApi(ref.watch(resourceCacheProvider)),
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
  static final _themes = <(Brightness, bool), ThemeData>{};

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final desk = ref.watch(atlasProvider);
    final preferences = ref.watch(appearanceProvider).value;
    final appearance = preferences?.value ?? const Appearance();
    final animate =
        appearance.animate && !MediaQuery.disableAnimationsOf(context);
    ThemeData theme(Brightness brightness) => _themes.putIfAbsent(
      (brightness, appearance.compact),
      () => LumaTheme.build(
        seed: const Color(0xFF186BD5),
        brightness: brightness,
        density: appearance.compact
            ? LumaDensity.compact
            : LumaDensity.comfortable,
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
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: !animate),
          child: AtlasWindowMotion(
            ready: preferences != null,
            enabled: animate,
            child: child!,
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
