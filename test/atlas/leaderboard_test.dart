import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/leaderboard.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/leaderboard_codec.dart';

import '../support/sample_feeds.dart';

class _SparseAsia extends SampleFeeds {
  bool failSecond = false;
  @override
  Object sample(Uri uri) {
    if (uri.path != '/v1/players/region') return super.sample(uri);
    final ids = uri.queryParameters['account_ids']!.split(',').map(int.parse);
    if (failSecond && ids.contains(142)) {
      throw const ResourceFailure(FailureKind.offline);
    }
    return [
      for (final id in ids.toList().reversed)
        if (id % 20 != 1)
          {
            'account_id': id,
            'region': id % 20 == 2 ? 'mp_hong_kong' : 'us_east',
          },
    ];
  }
}

class _Gateway extends SampleFeeds {
  ResourceFailure error = const ResourceFailure(
    FailureKind.unavailable,
    status: 504,
  );
  @override
  Object sample(Uri uri) {
    if (uri.path.endsWith('/scoreboards/players') &&
        uri.queryParameters['limit'] == '1001') {
      throw error;
    }
    return super.sample(uri);
  }
}

void main() {
  test('英雄积分整块超时只补本页，同页复用本地，保留原赛季与起始名次', () async {
    final source = _Gateway()..rankedPlayers = 320;
    final api = DeadlockApi(
      ResourceCache(MemoryDocuments(), GameDocuments(source)),
    );
    final season = (await api.rankedSeasons().open().last).value.first;
    final board = api.leaderboard(LadderFilter(season, hero: 72, page: 2));
    final page = (await board.open().last).value;
    expect(page.hasNext, isTrue);
    expect(page.entries.first.position, 101);
    expect(page.entries.last.position, 200);
    final params = source.requests.last.queryParameters;
    expect(params['hero_id'], '72');
    expect(params['min_unix_timestamp'], '${season.start}');
    expect(params['limit'], '101');
    expect(params['start'], '101');
    source.offline = true;
    expect((await board.open().last).value.entries, hasLength(100));
    expect(source.requests, hasLength(3));
  });

  test('网关告知等待时不更改分页参数重试', () async {
    final source = _Gateway()
      ..error = const ResourceFailure(
        FailureKind.unavailable,
        status: 503,
        retryAfter: Duration(seconds: 40),
      );
    final api = DeadlockApi(
      ResourceCache(MemoryDocuments(), GameDocuments(source)),
    );
    final season = (await api.rankedSeasons().open().last).value.first;
    await expectLater(
      api.leaderboard(LadderFilter(season, hero: 1)).open().last,
      throwsA(isA<ResourceFailure>()),
    );
    expect(source.requests, hasLength(2));
  });
  test('离开地区榜取消后续批次，稀少地区分段查找且不误报尾页', () async {
    final sample = _SparseAsia()..rankedPlayers = 6100;
    final api = DeadlockApi(
      ResourceCache(MemoryDocuments(), GameDocuments(sample)),
    );
    final period = (await api.rankedSeasons().open().last).value.first;
    final filter = LadderFilter(period, region: LadderRegion.oceania);
    final progress = await api.leaderboard(filter).open().first;
    expect(progress.refreshing, isTrue);
    expect(sample.paths.where((p) => p.endsWith('/region')), hasLength(2));
    final partial = (await api.leaderboard(filter).open().last).value;
    expect(partial.scanned, 6000);
    expect(partial.canContinue, isTrue);
    expect(partial.entries, isEmpty);
    final rest =
        (await api.leaderboard(filter, scanRounds: 2).open().last).value;
    expect(rest.scanned, 6100);
    expect(rest.hasNext, isFalse);
    expect(rest.canContinue, isFalse);
    expect(sample.paths.where((p) => p.endsWith('/region')), hasLength(61));
  });

  test('全球前 100 仅有五名亚洲玩家时，按顺序跨块补足地区榜，翻页无重复', () async {
    final sample = _SparseAsia()..rankedPlayers = 2500;
    final api = DeadlockApi(
      ResourceCache(MemoryDocuments(), GameDocuments(sample)),
    );
    final season = (await api.rankedSeasons().open().last).value.first;
    final first = LadderFilter(season, region: LadderRegion.asia);
    final updates = await api.leaderboard(first).open().toList();
    expect(updates.first.refreshing, isTrue);
    expect(updates.first.value.entries.length, inInclusiveRange(1, 10));
    expect(updates.last.refreshing, isFalse);
    final page = updates.last.value;
    expect(page.hasNext, isTrue);
    expect(
      page.entries.map((e) => e.position),
      List.generate(100, (i) => i + 1),
    );
    expect(
      page.entries.map((e) => e.account),
      List.generate(100, (i) => 42 + 20 * i),
    );
    expect(page.scanned, 2001);
    final next =
        (await api
                .leaderboard(
                  LadderFilter(season, region: LadderRegion.asia, page: 2),
                )
                .open()
                .last)
            .value;
    expect(next.entries, hasLength(25));
    expect(next.hasNext, isFalse);
    expect(next.entries.first.position, 101);
    expect(next.entries.first.account, 2042);
    expect(next.entries.last.account, 2522);
    final queries = sample.requests;
    expect(queries.where((r) => r.path.endsWith('/region')), hasLength(25));
    expect(queries.where((r) => r.path.endsWith('/players')), hasLength(3));
    final count = queries.length;
    sample.offline = true;
    expect(
      (await api.leaderboard(first).open().last).value.entries,
      hasLength(100),
    );
    expect(queries.length, count);
  });

  test('扫描中地区查询失败不跳过这批玩家，恢复后继续复用已有的批次', () async {
    final sample = _SparseAsia()
      ..rankedPlayers = 240
      ..failSecond = true;
    final api = DeadlockApi(
      ResourceCache(MemoryDocuments(), GameDocuments(sample)),
    );
    final season = (await api.rankedSeasons().open().last).value.first;
    final query = api.leaderboard(
      LadderFilter(season, hero: 1, region: LadderRegion.asia),
    );
    await expectLater(query.open().last, throwsA(isA<ResourceFailure>()));
    sample.failSecond = false;
    final page = (await query.open().last).value;
    expect(page.entries, hasLength(12));
    expect(page.entries[5].account, 142);
    expect(page.entries[5].position, 6);
    expect(page.hasNext, isFalse);
    expect(sample.paths.where((p) => p.endsWith('/region')), hasLength(4));
    expect(
      sample.requests
          .firstWhere((r) => r.path.endsWith('/players'))
          .queryParameters['hero_id'],
      '1',
    );
  });

  test('赛季只展示已开始的普通天梯时段', () {
    final seasons = compactSeasons([
      {
        'name': '乱斗',
        'ranked_type': 'brawl',
        'intervals': [
          {'start_timestamp': 10, 'end_timestamp': 20},
        ],
      },
      {
        'name': '天梯',
        'ranked_type': 'normal',
        'intervals': [
          {'interval': 1, 'start_timestamp': 20, 'end_timestamp': 30},
          {'interval': 2, 'start_timestamp': 30, 'end_timestamp': 50},
          {'interval': 3, 'start_timestamp': 50, 'end_timestamp': 80},
        ],
      },
    ]);
    expect(
      periodsFrom(seasons, now: DateTime.fromMillisecondsSinceEpoch(30000)),
      [
        (label: '天梯 · 2', start: 30, end: null),
        (label: '天梯 · 1', start: 20, end: 30),
      ],
    );
  });

  test('保留原始名次和并列名次，丢弃重复、身份不确定和未定级的玩家', () {
    const row = {
      'account_id': 42,
      'rank': 3,
      'matches': 14,
      'badge': 116,
      'value': 72000.0,
      'badge_progress': 7000,
    };
    final page = LadderPage(
      ladderFrom(
        compactLadder([
          row,
          row,
          {...row, 'account_id': 77},
          {...row, 'account_id': 21, 'rank': 1},
          {
            ...row,
            'account_id': 0,
            'possible_account_ids': [1, 2],
          },
          {...row, 'account_id': 76, 'badge': 0},
          {...row, 'account_id': 12, 'matches': 9},
          {...row, 'account_id': 3, 'rank': 101},
          {...row, 'account_id': 1 << 32},
        ]),
      ),
      1,
    );
    expect(page.hasNext, isTrue);
    final entries = page.entries;
    expect(entries.map((e) => e.position), [1, 3, 3]);
    expect(entries.map((e) => e.account), unorderedEquals([21, 42, 77]));
    expect(entries.first.rank.badge, 116);
    expect(entries.first.points, 72000);
    expect(entries.first.progress, 7000);
    expect(
      ladderFrom([
        {...row, 'badge': 0},
      ]),
      isEmpty,
    );
    expect(
      () => compactLadder([
        {'rank': 1, 'name': '重复昵称'},
      ]),
      throwsFormatException,
    );
  });

  test('按账号合并英雄统计，榜单场次变化时不显示另一批数据的胜负', () {
    const base = {'account_id': 42, 'matches_played': 10, 'wins': 6};
    final forms = ladderFormsFrom(
      compactLadderDetails(
        [
          {...base, 'hero_id': 4},
          {...base, 'hero_id': 3},
          {...base, 'hero_id': 1},
          {...base, 'hero_id': 5, 'matches_played': 22},
          {...base, 'hero_id': 6, 'wins': 11},
          {...base, 'hero_id': 0},
          {...base, 'account_id': 77, 'hero_id': 2},
        ],
        '42',
        regions: false,
      ),
    );
    expect(forms.keys, [42]);
    final form = forms[42]!;
    expect(form.favorites, [5, 1, 3]);
    expect(form.total.total, 52);
    final entry = ladderFrom([
      {
        'account_id': 42,
        'rank': 1,
        'matches': 10,
        'badge': 114,
        'value': 64000,
      },
    ]).single;
    expect(entry.results(form, 1)?.percentage, '60%');
    expect(entry.results(form, null), isNull);
    expect(entry.results(form, 5), isNull);
    expect(entry.results(form, 2), isNull);
    expect(entry.results(null, null), isNull);
  });

  test('按已知服务器集群显示大区，不臆测未知地区', () {
    final regions = ladderRegionsFrom([
      {'account_id': 1, 'region': 'dpkt-frankfurt'},
      {'account_id': 2, 'region': 'US_east'},
      {'account_id': 3, 'region': 'new_cluster'},
      {'account_id': 4, 'region': 'hong_kong'},
      {'account_id': 5, 'region': ''},
      {'account_id': 6, 'region': 'mp_hong_kong'},
      {'account_id': 7, 'region': 'europe'},
    ]);
    expect(regions, {
      1: LadderRegion.europe,
      2: LadderRegion.northAmerica,
      3: LadderRegion.other,
      4: LadderRegion.asia,
      6: LadderRegion.asia,
      7: LadderRegion.europe,
    });
  });

  test('榜单按天梯时段及英雄请求，资料分三批归档，切榜优先复用本地文档', () async {
    final feeds = SampleFeeds();
    final store = MemoryDocuments();
    final api = DeadlockApi(ResourceCache(store, GameDocuments(feeds)));
    final seasons = (await api.rankedSeasons().open().last).value;
    final season = seasons.last;
    expect(season.end, 1750000000);
    final all =
        (await api.leaderboard(LadderFilter(season)).open().last).value.entries;
    final solo =
        (await api.leaderboard(LadderFilter(season, hero: 1)).open().last)
            .value;
    final ids = all.map((e) => e.account);
    final profiles =
        (await api.ladderProfiles([...ids, 0, 42]).open().last).value;
    final regions = (await api.ladderRegions(ids).open().last).value;
    final forms = (await api.ladderForms(ids, season).open().last).value;
    expect(profiles[42]?.name, '参赛者42');
    expect(regions[42], LadderRegion.asia);
    expect(all.first.results(forms[42], null)?.total, 31);
    expect(solo.entries.first.results(forms[42], 1)?.wins, 14);
    expect(feeds.requests, hasLength(6));
    for (final uri in feeds.requests) {
      final params = uri.queryParameters;
      if (uri.path.endsWith('/players') || uri.path.endsWith('/hero-stats')) {
        expect(params['game_mode'], 'normal');
        expect(params['match_mode'], 'ranked');
        expect(params['min_unix_timestamp'], '1700000000');
        expect(params['max_unix_timestamp'], '1749999999');
      }
      if (uri.path.endsWith('/players')) {
        expect(params['sort_by'], 'rank');
        expect(params['min_matches'], '10');
        expect(params['limit'], '1001');
      }
      if (uri.path.startsWith('/v1/players/')) {
        expect(params['account_ids'], ids.join(','));
      }
    }
    expect(feeds.requests[1].queryParameters, isNot(contains('hero_id')));
    expect(feeds.requests[2].queryParameters['hero_id'], '1');
    expect(
      store.values.values.every((doc) => !doc.body.contains('history')),
      isTrue,
    );
    feeds.offline = true;
    final reordered = ids.toList().reversed;
    expect(
      (await api.ladderProfiles(reordered).open().last).value,
      hasLength(36),
    );
    expect(
      (await api.ladderRegions(reordered).open().last).value,
      hasLength(36),
    );
    expect(
      (await api.ladderForms(reordered, season).open().last).value,
      hasLength(36),
    );
    expect(
      (await api.leaderboard(LadderFilter(season)).open().last).value.entries,
      hasLength(36),
    );
    expect(feeds.requests, hasLength(6));
    expect(() => api.participants(ids), throwsArgumentError);
    expect(
      () => api.ladderProfiles(List.generate(101, (i) => i + 1)),
      throwsArgumentError,
    );
    expect(() => api.ladderForms([0], season), throwsArgumentError);
  });
}
