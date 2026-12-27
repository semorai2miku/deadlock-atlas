import 'dart:math';

import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/leaderboard.dart';
import 'package:luma/src/deadlock/query.dart';

typedef LadderScores = Query<List<LadderEntry>> Function(int start, int take);
typedef _Block = ({Snapshot<List<LadderEntry>> data, int size});
typedef LadderLocations = Query<Map<int, LadderRegion>> Function(
  Iterable<int> ids,
);

/// 积分接口支持赛季、英雄和起始名次，地区需要按账号另查。
/// 全球榜和地区榜共用积分块、服务器批次及其本地缓存。
final class LadderQuery implements QuerySource<LadderPage> {
  LadderQuery({
    required this.filter,
    required this.scores,
    required this.regions,
    required this.scanRounds,
  }) : assert(scanRounds > 0);

  static const blockSize = 1000;
  static const _blocksPerRound = 6;
  final LadderFilter filter;
  final LadderScores scores;
  final LadderLocations regions;
  final int scanRounds;

  @override
  Object get identity =>
      (scores(1, blockSize).identity, filter.region, filter.page, scanRounds);

  /// 网关临时无法返回整块时，只补一次当前页，保持赛季、英雄和名次不变。
  /// 已有本地快照、限流或要求延后重试时，沿用原查询的恢复策略。
  Stream<_Block> _read(int start, int pageStart, bool force) async* {
    final block = scores(start, blockSize);
    final page = scores(pageStart, LadderFilter.limit);
    if (!force) {
      final local = await page.cache.read(page.resource);
      if (local != null && local.isFresh(DateTime.now().toUtc())) {
        yield (data: await page.open().last, size: LadderFilter.limit);
        return;
      }
    }
    try {
      await for (final data in block.open(force: force)) {
        yield (data: data, size: blockSize);
      }
    } on ResourceFailure catch (error) {
      final gatewayError = const {502, 503, 504}.contains(error.status);
      if (!gatewayError || error.retryAfter != null) rethrow;
      await for (final data in page.open(force: force)) {
        yield (data: data, size: LadderFilter.limit);
      }
    }
  }

  @override
  Stream<Snapshot<LadderPage>> open({bool force = false}) async* {
    final region = filter.region;
    if (region != null) {
      Snapshot<LadderPage>? partial;
      try {
        await for (final snapshot in _regional(region, force)) {
          partial = snapshot;
          yield snapshot;
        }
      } on ResourceFailure catch (error) {
        if (!error.isTemporary ||
            partial == null ||
            partial.value.entries.isEmpty) {
          rethrow;
        }
        yield Snapshot(partial.value, partial.checkedAt, failure: error);
      }
      return;
    }
    final start = (filter.start - 1) ~/ blockSize * blockSize + 1;
    await for (final block in _read(start, filter.start, force)) {
      final data = block.data;
      yield Snapshot(
        LadderPage(data.value, filter.start),
        data.checkedAt,
        refreshing: data.refreshing,
        failure: data.failure,
      );
    }
  }

  Stream<Snapshot<LadderPage>> _regional(
    LadderRegion region,
    bool force,
  ) async* {
    final result = _RegionalPage(region, filter.start);
    final limit = _blocksPerRound * scanRounds;
    DateTime? checked;
    ResourceFailure? stale;
    var next = 1;
    for (var block = 0; block < limit; block++) {
      final start = next;
      final part = await _read(start, start, force).last;
      final end = next = start + part.size;
      final board = part.data;
      checked ??= board.checkedAt;
      stale ??= board.failure;
      final hasMore = board.value.any((entry) => entry.position >= end);
      final players = board.value
          .where((entry) => entry.position >= start && entry.position < end)
          .toList();
      if (players.isEmpty) {
        final pause = hasMore && block + 1 == limit;
        yield Snapshot(
          result.page(canContinue: pause),
          checked,
          refreshing: hasMore && !pause,
          failure: stale,
        );
        if (pause || !hasMore) return;
        continue;
      }

      // 等待同一组内的请求全部完成后按原始积分顺序计数。批次失败即停止，
      // 避免漏掉排在前面的玩家。逐组交付也让切换地区及时取消旧查询。
      var first = 0;
      while (first < players.length) {
        final width = result.nearEnd ? 1 : 2;
        final stop = min(players.length, first + width * LadderFilter.limit);
        final batches = [
          for (var i = first; i < stop; i += LadderFilter.limit)
            players.sublist(i, min(i + LadderFilter.limit, stop)),
        ];
        final lookups = await Future.wait([
          for (final batch in batches)
            regions(batch.map((e) => e.account)).open().last,
        ]);
        for (final (i, lookup) in lookups.indexed) {
          stale ??= lookup.failure;
          result.add(batches[i], lookup.value);
          if (result.full) break;
        }
        first = stop;
        final done = result.full || (first == players.length && !hasMore);
        final pause = !done && first == players.length && block + 1 == limit;
        yield Snapshot(
          result.page(canContinue: pause),
          checked,
          refreshing: !done && !pause,
          failure: stale,
        );
        if (done || pause) return;
      }
    }
  }
}

/// 地区名次按已归属到该地区的玩家计算。仅保存所需页及一个下一页标记。
final class _RegionalPage {
  _RegionalPage(this.region, this.start);

  final LadderRegion region;
  final int start;
  final _seen = <int>{};
  final _entries = <LadderEntry>[];
  int _matched = 0;
  int? _previousRank;
  int _position = 0;

  bool get nearEnd => _entries.length >= 80;
  bool get full => _matched >= start + LadderFilter.limit;

  void add(List<LadderEntry> batch, Map<int, LadderRegion> locations) {
    for (final entry in batch) {
      if (!_seen.add(entry.account) || locations[entry.account] != region) {
        continue;
      }
      _matched++;
      if (full) return;
      if (entry.position != _previousRank) _position = _matched;
      _previousRank = entry.position;
      if (_matched >= start) _entries.add(entry.withPosition(_position));
    }
  }

  LadderPage page({bool canContinue = false}) => LadderPage.regional(
    _entries,
    hasNext: full,
    scanned: _seen.length,
    canContinue: canContinue,
  );
}
