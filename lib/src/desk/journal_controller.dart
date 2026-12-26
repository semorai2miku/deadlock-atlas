import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/atlas/updates.dart';
import 'package:luma/src/deadlock/update_feed.dart';

/// 一个应用进程共享一份公告和一次自动检查。页面切换和战绩刷新只读这份状态。
final class JournalController extends ChangeNotifier {
  JournalController(this._store, this._feed);
  final JournalStore _store;
  final UpdateFeed _feed;
  Journal journal = Journal(const []);
  final versions = ValueNotifier<List<PatchPeriod>>([]);
  bool checking = false;
  bool closed = false;
  DateTime? checkedAt;
  ResourceFailure? officialError;
  ResourceFailure? chineseError;
  bool storageError = false;

  Future<void>? _startup;
  Future<void>? _checking;
  final _downloads = <Uri, Future<void>>{};
  final _errors = <Uri, ResourceFailure>{};
  bool downloading(GameUpdate entry) => _downloads.containsKey(entry.link);
  ResourceFailure? problem(GameUpdate entry) => _errors[entry.link];

  Future<void> start() => _startup ??= _restore();

  Future<void> _restore() async {
    try {
      var saved = await _store.read();
      if (saved.isEmpty && !closed) {
        saved = await _feed.importPrevious();
        if (saved.isNotEmpty && !closed) await _store.save(saved);
      }
      if (closed) return;
      journal = Journal(saved);
      versions.value = PatchPeriod.from(journal.official);
    } on Exception {
      storageError = true;
    }
    if (!closed) await check();
  }

  Future<void> check() {
    if (closed) return Future.value();
    return _checking ??= _check().whenComplete(() => _checking = null);
  }

  Future<void> _save(List<GameUpdate> rows) async {
    if (closed || rows.isEmpty) return;
    final changed = storageError ? rows : journal.changes(rows);
    if (changed.isEmpty) return;
    try {
      await _store.save(changed);
    } on Exception {
      storageError = true;
    }
    if (closed) return;
    journal = journal.merge(changed);
    notifyListeners();
  }

  static ResourceFailure _failure(Object e) =>
      e is ResourceFailure ? e : const ResourceFailure(FailureKind.invalid);

  Future<void> _check() async {
    checking = true;
    officialError = chineseError = null;
    notifyListeners();
    try {
      try {
        final rows = await _feed.list(chinese: false);
        if (rows.isEmpty) throw const ResourceFailure(FailureKind.invalid);
        checkedAt = DateTime.now();
        await _save(rows);
        if (!closed) versions.value = PatchPeriod.from(journal.official);
      } on Exception catch (e) {
        officialError = _failure(e);
        if (!closed) versions.value = PatchPeriod.from(journal.official);
        return;
      }
      if (closed || !journal.needsChinese) return;
      try {
        // 上次已拿到新版目录、但正文限频时，只补正文。
        final latest = journal.chinese.firstOrNull;
        if (latest == null ||
            latest.published.isBefore(journal.official.first.published)) {
          final rows = await _feed.list(chinese: true);
          if (rows.isEmpty) throw const ResourceFailure(FailureKind.invalid);
          await _save(rows);
        }
        final entry = journal.chinese.firstOrNull;
        if (!closed && entry != null && !entry.complete) {
          await download(entry);
          chineseError = problem(entry);
        }
      } on Exception catch (e) {
        chineseError = _failure(e);
      }
    } finally {
      checking = false;
      if (!closed) notifyListeners();
    }
  }

  Future<void> download(GameUpdate entry) {
    final row = journal[entry.link];
    if (closed || row == null || row.complete || row.articleId == null) {
      return Future.value();
    }
    final active = _downloads[row.link];
    if (active != null) return active;
    _errors.remove(row.link);
    final task = _download(row).whenComplete(() {
      final _ = _downloads.remove(row.link);
      if (!closed) notifyListeners();
    });
    _downloads[row.link] = task;
    notifyListeners();
    return task;
  }

  Future<void> _download(GameUpdate entry) async {
    try {
      final text = await _feed.body(entry.articleId!);
      if (closed) return;
      await _save([(journal[entry.link] ?? entry).withArticle(text)]);
      if (entry.link == journal.chinese.firstOrNull?.link) chineseError = null;
    } on Exception catch (e) {
      _errors[entry.link] = _failure(e);
    }
  }

  /// 按用户意愿在前台逐条补齐历史正文。退出、暂停或限频就停止，已完成的不会再下载。
  bool savingHistory = false;
  bool _running = false;
  bool historyPaused = false;
  Completer<void>? _pause;
  Timer? _wait;
  int get pending => journal.chinese.where((e) => !e.complete).length;

  Future<void> saveHistory() async {
    if (closed || _running || checking) return;
    _running = true;
    historyPaused = false;
    savingHistory = true;
    notifyListeners();
    try {
      for (final entry in journal.chinese.where((e) => !e.complete)) {
        if (closed || !savingHistory) break;
        await download(entry);
        if (problem(entry) != null) {
          historyPaused = true;
          break;
        }
        if (!savingHistory || closed || pending == 0) break;
        final pause = _pause = Completer<void>();
        _wait = Timer(const Duration(seconds: 6), pause.complete);
        await pause.future;
        _pause = null;
        _wait = null;
      }
    } finally {
      savingHistory = false;
      _running = false;
      if (!closed) notifyListeners();
    }
  }

  void stopSaving() {
    savingHistory = false;
    if (!closed) notifyListeners();
    _wait?.cancel();
    final pending = _pause;
    if (pending != null && !pending.isCompleted) pending.complete();
  }

  @override
  void dispose() {
    closed = true;
    stopSaving();
    versions.dispose();
    super.dispose();
  }
}
