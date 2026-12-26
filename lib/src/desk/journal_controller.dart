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
    final latest = journal.official.firstOrNull?.published;
    final recent =
        journal.chineseCount >= 10 &&
        latest != null &&
        DateTime.now().difference(latest) < const Duration(days: 7);
    // 两个来源独立完成。Steam 连不上也不能阻塞英雄统计的版本筛选。
    Future<void> load(bool chinese) async {
      try {
        final rows = await _feed.list(chinese: chinese, recent: recent);
        if (rows.isEmpty) throw const ResourceFailure(FailureKind.invalid);
        if (closed) return;
        checkedAt = DateTime.now();
        await _save(rows);
      } on Exception catch (e) {
        if (chinese) {
          chineseError = _failure(e);
        } else {
          officialError = _failure(e);
        }
      } finally {
        if (!closed && !chinese) {
          versions.value = PatchPeriod.from(journal.official);
        }
      }
    }

    try {
      await Future.wait([load(false), load(true)]);
    } finally {
      checking = false;
      if (!closed) notifyListeners();
    }
  }

  @override
  void dispose() {
    closed = true;
    versions.dispose();
    super.dispose();
  }
}
