import 'dart:async';

import 'package:flutter/services.dart' show appBuildName;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/app/appearance_controller.dart';
import 'package:luma/src/app/maintenance_exit.dart';
import 'package:luma/src/app/providers.dart';
import 'package:luma/src/app/setup_transfer.dart';
import 'package:luma/src/app/steam_account.dart';
import 'package:luma/src/app/steam_draft.dart';
import 'package:luma/src/app/theme_transition.dart';
import 'package:luma/src/app/wiki_sync.dart';
import 'package:luma/src/app/window_caption.dart';
import 'package:luma/src/app/windows_desktop.dart';
import 'package:luma/src/app/windows_viewport.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/release.dart';
import 'package:luma/src/atlas/updates.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/atlas_storage/update_journal.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/release_feed.dart';
import 'package:luma/src/deadlock/update_feed.dart';
import 'package:luma/src/desk/journal_controller.dart';
import 'package:luma/src/desk/motion.dart';
import 'package:luma/src/desk/release_check.dart';
import 'package:luma/src/desk/shell.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:luma/storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

final atlasProvider = Provider<AtlasState>((ref) {
  final web = ref.watch(publicJsonProvider);
  final shelf = createWikiShelf();
  final preferences = DriftPreferences(ref.watch(databaseProvider));
  late final AtlasState state;
  final wiki = WikiSync(
    shelf,
    preferences,
    web.publicFile,
    (book) => state.replaceWiki(book),
  );
  state = AtlasState(
    api: DeadlockApi(ref.watch(resourceCacheProvider), wiki: shelf.current),
    updates: JournalController(
      DriftJournal(ref.watch(databaseProvider)),
      UpdateFeed(
        ref.watch(documentClientProvider),
        legacy: ref.watch(resourceCacheProvider),
      ),
    ),
    local: LocalLibrary(preferences),
    checkWiki: () => wiki.check(manual: true),
    detectAccount: WindowsDesktop.available ? detectSteamAccount : null,
    copyImage: WindowsDesktop.available ? WindowsDesktop.copyImage : null,
    drafts: SteamDraftGateway.current,
    checkRelease: ReleaseFeed(web, redirect: web.redirect).check,
    setupTransfer: WindowsDesktop.installed
        ? () => WindowsSetupTransfer(WindowsDesktop.startUpdate)
        : null,
    openArticle: (uri) async =>
        (GameUpdate.allowed(uri) ||
            WikiPage.allowed(uri) ||
            Project.allows(uri)) &&
        await launchUrl(uri, mode: LaunchMode.externalApplication),
  );
  ref.onDispose(state.dispose);
  ref.onDispose(wiki.dispose);
  unawaited(wiki.check());
  unawaited(
    ref.read(appearanceProvider.future).then((preferences) async {
      if (!ref.mounted) return;
      state.useLanguage(preferences.value.language);
      await state.start();
    }),
  );
  return state;
});

class AtlasApp extends ConsumerStatefulWidget {
  const AtlasApp({this.installed = appBuildName, super.key});
  final String? installed;

  @override
  ConsumerState<AtlasApp> createState() => _AtlasAppState();
}

class _AtlasAppState extends ConsumerState<AtlasApp> {
  final _desktop = WindowsDesktop();
  final _maintenance = MaintenanceExit();
  final _themes = <Brightness, ThemeData>{};
  (int, DynamicSchemeVariant)? _palette;

  @override
  void initState() {
    super.initState();
    _desktop.onMaintenance = (request, {required removal}) =>
        _maintenance.prepare(
          request,
          removal: removal,
          preferences: ref.read(appearanceProvider.notifier).pending,
          desk: ref.read(atlasProvider),
          restore: _desktop.restore,
        );
    _desktop.onWithdraw = _maintenance.withdraw;
    _desktop.addListener(_accentChanged);
    ref.listenManual(
      appearanceProvider.select((state) => state.value?.value.language),
      (_, language) {
        if (language == null) return;
        _desktop.setLanguage(language);
        ref.read(atlasProvider).useLanguage(language);
      },
      fireImmediately: true,
    );
    ref.listenManual(
      appearanceProvider.select((state) => state.value?.value.minimizeOnClose),
      (_, enabled) {
        if (enabled != null) _desktop.configure(enabled);
      },
      fireImmediately: true,
    );
  }

  void _accentChanged() => setState(() {});

  @override
  void dispose() {
    _desktop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final desk = ref.watch(atlasProvider);
    final preferences = ref.watch(appearanceProvider).value;
    final appearance = preferences?.value ?? const Appearance();
    final animate =
        appearance.animate && !MediaQuery.disableAnimationsOf(context);
    final seed = appearance.themeColor(_desktop.value);
    final variant = appearance.tint == ThemeTint.gray
        ? DynamicSchemeVariant.monochrome
        : DynamicSchemeVariant.vibrant;
    // 只保留当前配色的明暗两套主题，避免反复自定义颜色时无界增长。
    if (_palette != (seed, variant)) {
      _themes.clear();
      _palette = (seed, variant);
    }
    ThemeData theme(Brightness brightness) =>
        _themes.putIfAbsent(brightness, () {
          final theme = LumaTheme.build(
            seed: Color(seed),
            variant: variant,
            brightness: brightness,
          );
          return theme.copyWith(
            scrollbarTheme: theme.scrollbarTheme.copyWith(
              trackVisibility: const WidgetStatePropertyAll(false),
              crossAxisMargin: 1,
              thickness: WidgetStateProperty.resolveWith(
                (states) =>
                    states.contains(WidgetState.hovered) ||
                        states.contains(WidgetState.dragged)
                    ? 7.0
                    : 4.0,
              ),
            ),
          );
        });
    return MaterialApp(
      navigatorKey: _maintenance.navigator,
      onGenerateTitle: (context) => context.l10n.appName,
      debugShowCheckedModeBanner: false,
      locale: Locale(appearance.language.name),
      supportedLocales: AtlasStrings.supportedLocales,
      localizationsDelegates: AtlasStrings.localizationsDelegates,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      themeAnimationStyle: AnimationStyle.noAnimation,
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
          child: ThemeTransition(
            brightness: Theme.of(context).brightness,
            enabled: animate && preferences != null,
            child: LumaDensityScope(
              compact: appearance.compact,
              child: WindowCaption(
                desktop: _desktop,
                child: AtlasWindowMotion(
                  ready: preferences != null,
                  enabled: animate,
                  child: child!,
                ),
              ),
            ),
          ),
        ),
      ),
      home: StartupRelease(
        installed: widget.installed,
        child: AtlasShell(
          pageTheme: PageTheme.new,
          systemAccent: _desktop.value,
          supportsTray: _desktop.supported,
          appearance: appearance,
          appearanceIssue: preferences?.issue != null,
          onAppearance: (next) =>
              unawaited(ref.read(appearanceProvider.notifier).apply(next)),
        ),
      ),
    );
  }
}
