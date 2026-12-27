import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/atlas/private_build.dart';
import 'package:luma/src/atlas/release.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/desk/journal_controller.dart';
import 'package:luma/src/desk/release_controller.dart';
import 'package:luma/src/l10n/language.dart';

enum ExitSafety { ready, unsaved, busy }

enum Section {
  home,
  profile,
  matches,
  stats,
  leaderboard,
  catalog,
  guides,
  updates,
  settings,
  about,
}

class StatFilters extends ChangeNotifier {
  DateTime? _patch;
  RankSpan _ranks = const RankSpan.all();
  MetaMode _mode = MetaMode.normal;
  int _revision = 0;

  DateTime? get patch => _patch;
  RankSpan get ranks => _ranks;
  MetaMode get mode => _mode;
  int get revision => _revision;

  void selectPatch(PatchPeriod? period) {
    _patch = period == null || period.current ? null : period.update.published;
    notifyListeners();
  }

  void selectRanks(RankSpan ranks) {
    _ranks = ranks;
    notifyListeners();
  }

  void selectMode(MetaMode mode) {
    _mode = mode;
    notifyListeners();
  }

  void refresh() {
    _revision++;
    notifyListeners();
  }
}

class AtlasState extends ChangeNotifier {
  AtlasState({
    required this.api,
    required this.local,
    required this.updates,
    this.detectAccount,
    this.openArticle,
    this.copyImage,
    this.checkRelease,
    this.setupTransfer,
    this.checkWiki,
    this.drafts,
  });
  final DeadlockApi api;
  final DraftGateway? drafts;
  final JournalController updates;
  final LocalLibrary local;
  final Future<int?> Function()? detectAccount;
  final Future<bool> Function(Uri)? openArticle;
  final Future<bool> Function(ui.Image)? copyImage;
  final Future<AppRelease?> Function()? checkRelease;
  final SetupTransfer Function()? setupTransfer;
  late final releases = ReleaseController(local.store, checkRelease);
  final Future<WikiCheck> Function()? checkWiki;
  Library library = const Library();
  Map<int, HeroEntry> _heroes = const {};
  Map<int, HeroEntry> get heroes => _heroes;
  HeroSearch? _heroSearch;

  void _setHeroes(Map<int, HeroEntry> data) {
    _heroes = data;
    _heroSearch = null;
  }

  bool matchesHero(int id, String term) {
    if (term.isEmpty) return true;
    final index = _heroSearch ??= HeroSearch(
      heroes,
      api.wiki?.heroNames ?? const {},
    );
    return index.matches(id, term);
  }

  bool ready = false;
  bool libraryError = false;
  bool loadingHeroes = false;
  bool heroError = false;
  bool _closed = false;
  Future<void> _writes = Future.value();

  final exitChecks = <ExitSafety Function()>{};

  Future<ExitSafety> prepareExit() async {
    Future<void> pending;
    do {
      pending = _writes;
      await pending;
    } while (pending != _writes);
    if (_closed) return ExitSafety.busy;
    var result = ExitSafety.ready;
    for (final check in exitChecks) {
      switch (check()) {
        case ExitSafety.ready:
          break;
        case ExitSafety.unsaved:
          result = ExitSafety.unsaved;
        case ExitSafety.busy:
          return ExitSafety.busy;
      }
    }
    return result;
  }

  /// 仅用于搜索页，关联账号始终从 library.linkedAccount 读取。
  int? current;

  /// 独立导航通知。单纯切页不让战绩行、已有图鉴和头像一起重建。
  final navigation = ValueNotifier(Section.home);

  /// 首页与数据页只订阅这份筛选状态，切换段位不会让个人资料和其他页面重建。
  final statistics = StatFilters();
  final rankedHero = ValueNotifier<int?>(null);
  Section get section => navigation.value;
  int selectedHero = 1;
  bool personalGuides = false;
  final _playerVersions = <int, int>{};
  int versionOf(int account) => _playerVersions[account] ?? 0;
  void refreshPlayer(int account) {
    _playerVersions[account] = versionOf(account) + 1;
    notifyListeners();
  }

  int revision = 0;
  final mountedPages = {Section.home};
  final queryFocus = FocusNode();

  Future<void> start() async {
    unawaited(updates.start());
    try {
      library = await local.load();
      libraryError = false;
    } on Exception {
      libraryError = true;
    }
    if (_closed) return;
    ready = true;
    notifyListeners();
    unawaited(loadHeroes());
  }

  int _heroGeneration = 0;

  void replaceWiki(WikiBook book) {
    if (_closed) return;
    api.replaceWiki(book);
    _heroSearch = null;
    _heroGeneration++;
    loadingHeroes = false;
    if (ready) {
      unawaited(loadHeroes());
    } else {
      notifyListeners();
    }
  }

  // Changing the catalog must not replace navigation, forms or player queries.
  void useLanguage(AppLanguage language) {
    if (_closed || api.language == language) return;
    api.useLanguage(language);
    _heroGeneration++;
    loadingHeroes = false;
    _setHeroes(const {});
    if (ready) unawaited(loadHeroes());
  }

  Future<void> loadHeroes() async {
    if (loadingHeroes || _closed) return;
    final requestedRevision = _heroGeneration;
    loadingHeroes = true;
    heroError = false;
    notifyListeners();
    try {
      await for (final data in api.heroes().open()) {
        if (_closed || _heroGeneration != requestedRevision) return;
        _setHeroes(data.value);
        heroError = data.failure != null;
        notifyListeners();
      }
    } on Exception {
      if (_heroGeneration == requestedRevision) heroError = true;
    } finally {
      if (!_closed && _heroGeneration == requestedRevision) {
        loadingHeroes = false;
        notifyListeners();
      }
    }
  }

  String heroName(int id) =>
      heroes[id]?.name ??
      (id == 0
          ? api.language.pick('未知英雄', 'Unknown hero')
          : api.language.pick('英雄 #$id', 'Hero #$id'));

  void select(Section next) {
    mountedPages.add(next);
    navigation.value = next;
    if (next != Section.settings &&
        next != Section.about &&
        heroes.isEmpty &&
        !loadingHeroes &&
        !heroError) {
      unawaited(loadHeroes());
    }
  }

  void viewPlayer(int? id) {
    if (current != id && current != library.linkedAccount) {
      _playerVersions.remove(current);
    }
    if (current != id) {
      current = id;
      notifyListeners();
    }
    select(Section.matches);
  }

  void openSearch() {
    viewPlayer(null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_closed) queryFocus.requestFocus();
    });
  }

  void showSavedGuides() {
    personalGuides = true;
    notifyListeners();
    select(Section.guides);
  }

  void showBuilds(int hero) {
    personalGuides = false;
    selectedHero = hero;
    notifyListeners();
    select(Section.guides);
  }

  void showHeroRanking(int hero) {
    rankedHero.value = hero;
    select(Section.leaderboard);
  }

  /// 顺序提交本地写入，成功之后再让所有页面看见新关联或新出装。
  Future<bool> change(Library Function(Library) update) {
    final task = _writes.then((_) async {
      if (_closed || libraryError) return false;
      try {
        final next = update(library);
        await local.save(next);
        if (_closed) return false;
        final changed = next.linkedAccount != library.linkedAccount;
        library = next;
        if (changed) {
          _playerVersions.removeWhere(
            (id, _) => id != current && id != next.linkedAccount,
          );
        }
        notifyListeners();
        return true;
      } on Exception {
        return false;
      }
    });
    _writes = task.then<void>((_) {});
    return task;
  }

  void remember(int id) {
    if (id == library.linkedAccount ||
        id == library.recent.firstOrNull ||
        id != current) {
      return;
    }
    unawaited(change((previous) => previous.remember(id)));
  }

  Future<void> clearCache() async {
    // 先让还在加载的战绩失去当前查询身份，避免清理后又写回最近玩家。
    current = null;
    if (!await change((previous) => previous.clearRecent())) {
      throw const FormatException('无法清除最近查询');
    }
    await api.clearCache();
    if (_closed) return;
    _setHeroes(const {});
    loadingHeroes = false;
    _heroGeneration++;
    _playerVersions.clear();
    heroError = false;
    mountedPages
      ..clear()
      ..add(section);
    revision++;
    notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    queryFocus.dispose();
    navigation.dispose();
    rankedHero.dispose();
    updates.dispose();
    statistics.dispose();
    super.dispose();
  }
}

class AtlasScope extends InheritedNotifier<AtlasState> {
  const AtlasScope({required AtlasState state, required super.child, super.key})
    : super(notifier: state);

  /// 仅读取依赖或执行命令时，不订阅整份桌面状态。
  static AtlasState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AtlasScope>()!.notifier!;
  static AtlasState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AtlasScope>()!.notifier!;
}
