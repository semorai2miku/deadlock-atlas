import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/deadlock/api.dart';

enum Section {
  home,
  profile,
  matches,
  stats,
  catalog,
  guides,
  updates,
  settings,
}

class AtlasState extends ChangeNotifier {
  AtlasState({
    required this.api,
    required this.local,
    required this.detectAccount,
    this.openArticle,
  });
  final DeadlockApi api;
  final LocalLibrary local;
  final Future<int?> Function() detectAccount;
  final Future<bool> Function(Uri)? openArticle;
  Library library = const Library();
  Map<int, HeroEntry> heroes = const {};
  bool ready = false;
  bool libraryError = false;
  bool loadingHeroes = false;
  bool heroError = false;
  bool _closed = false;
  Future<void> _writes = Future.value();

  /// 仅用于搜索页，关联账号始终从 library.linkedAccount 读取。
  int? current;

  /// 独立导航通知。单纯切页不让战绩行、已有图鉴和头像一起重建。
  final navigation = ValueNotifier(Section.home);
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

  Future<void> loadHeroes() async {
    if (loadingHeroes || _closed) return;
    final requestedRevision = revision;
    loadingHeroes = true;
    heroError = false;
    notifyListeners();
    try {
      await for (final data in api.heroes().open()) {
        if (_closed || revision != requestedRevision) return;
        heroes = data.value;
        heroError = data.failure != null;
        notifyListeners();
      }
    } on Exception {
      if (revision == requestedRevision) heroError = true;
    } finally {
      if (!_closed && revision == requestedRevision) {
        loadingHeroes = false;
        notifyListeners();
      }
    }
  }

  String heroName(int id) => heroes[id]?.name ?? (id == 0 ? '未知英雄' : '英雄 #$id');

  void select(Section next) {
    mountedPages.add(next);
    navigation.value = next;
    if (next != Section.settings &&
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
    await api.cache.clear();
    if (_closed) return;
    heroes = const {};
    loadingHeroes = false;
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
