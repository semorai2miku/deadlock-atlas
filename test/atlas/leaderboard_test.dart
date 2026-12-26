import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/leaderboard.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/leaderboard_codec.dart';

import '../support/sample_feeds.dart';

void main() {
  final now = DateTime.utc(2026, 12, 26, 13);
  final week = LadderFilter.recent(7, now: now);

  test('近期榜按 UTC 自然日起算，赛季只展示已开始的普通天梯时段', () {
    expect(
      week.start,
      DateTime.utc(2026, 12, 20).millisecondsSinceEpoch ~/ 1000,
    );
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
    ]);
    expect(regions, {
      1: LadderRegion.europe,
      2: LadderRegion.northAmerica,
      3: LadderRegion.other,
      4: LadderRegion.asia,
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
        expect(params['limit'], '101');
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
