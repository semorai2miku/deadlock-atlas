import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/build_batch.dart';
import 'package:luma/src/deadlock/community_feed.dart';
import 'package:luma/src/deadlock/statistics_codec.dart';

import '../support/sample_feeds.dart';

Map<String, dynamic> _sample(
  int id,
  int matches,
  int wins, {
  int hero = 1,
  int? players,
}) => {
  'hero_id': hero,
  'hero_build_id': id,
  'matches': matches,
  'wins': wins,
  'losses': matches - wins,
  'players': players ?? matches,
  'bucket': 0,
};

Map<String, dynamic> _guide(
  int id, {
  int hero = 1,
  int item = 2,
  int skill = 1,
}) => {
  'hero_build': {
    'hero_id': hero,
    'hero_build_id': id,
    'name': '<$hero> name #$id',
    'author_account_id': id + 40,
    'details': {
      'ability_order': {
        'currency_changes': [
          {'ability_id': skill, 'currency_type': 2, 'delta': -1},
        ],
      },
      'mod_categories': [
        {
          'name': 'Core',
          'mods': [
            {'ability_id': item},
            {'ability_id': 3},
          ],
        },
      ],
    },
  },
};

class _Feed extends SampleFeeds {
  bool invalid = false;
  @override
  Object graph(String query) {
    if (invalid) {
      return {
        'errors': [
          {'message': 'temporarily unavailable'},
        ],
        'data': <String, dynamic>{},
      };
    }
    return super.graph(query);
  }

  @override
  Object sample(Uri uri) {
    if (uri.path.endsWith('/hero-build-stats')) {
      return [for (int i = 1; i <= 26; i++) _sample(i, 50 - i, i ~/ 2)];
    }
    if (uri.path.endsWith('/builds')) {
      if (uri.queryParameters['build_id'] != null) {
        return [_guide(696713, hero: 6), _guide(696713, hero: 72)];
      }
      return [
        for (int i = 1; i <= 26; i++)
          _guide(i, item: i == 2 ? 808 : 2, skill: i == 3 ? 999 : 1),
      ];
    }
    return super.sample(uri);
  }
}

void main() {
  final feeds = _Feed();
  late DeadlockApi api;
  late ItemCatalog catalog;
  const hero = HeroEntry(
    id: 1,
    name: 'One',
    alias: 'one',
    icon: null,
    card: null,
    skills: ['fire'],
  );
  setUp(() async {
    feeds
      ..invalid = false
      ..requests.clear();
    api = DeadlockApi(ResourceCache(MemoryDocuments(), GameDocuments(feeds)));
    catalog = (await api.items().open().last).value;
  });
  Future<BuildListing> first({int start = 0}) async => (await CommunityFeed(
    api,
    catalog,
    1,
    BuildOrder.popular,
    '',
    start,
    character: hero,
  ).open().last).value;
  test('同号跨英雄选择和收藏隔离，保存作者，支持没有作者的旧收藏', () async {
    final entries = (await CommunityFeed(
      api,
      catalog,
      72,
      BuildOrder.popular,
      '696713',
      0,
    ).open().last).value.entries;
    expect(entries.map((e) => e.hero), [72, 6]);
    final saved = SavedGuide.copy(entries.first);
    expect(saved.name, '<72> name #696713');
    expect(SavedGuide.fromJson(saved.toJson())!.author, 696753);
    expect(
      SavedGuide.fromJson(saved.toJson()..remove('author'))!.author,
      isNull,
    );
    expect(
      SavedGuide.fromJson(saved.toJson()..['author'] = -1)!.author,
      isNull,
    );
    expect(feeds.paths, isNot(contains('/v1/graphql')));
  });
  test('仅按选用量与人数排序，去重并排除错误英雄、非总桶和空样本', () {
    final samples = buildUsageFrom([
      _sample(10, 100, 23),
      _sample(8, 100, 100, players: 1),
      _sample(3, 55, 50),
      _sample(3, 24, 20),
      _sample(1, 1234, 671, hero: 2),
      _sample(2, 0, 0),
      _sample(4, 210, 120)..['bucket'] = 1,
      _sample(0, 221, 120),
    ], 1);
    expect(samples.map((x) => x.id), [10, 8, 3]);
    expect(samples.last.results.total, 55);
    expect(
      () => buildUsageFrom([_sample(1, 10, 11)], 1),
      throwsFormatException,
    );
  });
  test('一次读取整批，忽略乱序、下架物品和错误英雄技能，缓存命中且翻页不串数据', () async {
    final page = await first();
    expect(page.fallback, isFalse);
    expect(page.entries.map((g) => g.id), [1, for (int i = 4; i <= 12; i++) i]);
    expect(page.nextStart, 12);
    final requests = feeds.requests.length;
    await first();
    expect(feeds.requests.length, requests);
    final second = await first(start: page.nextStart!);
    expect(second.entries.first.id, 13);
    expect(second.entries.last.id, 24);
    expect(feeds.paths.where((p) => p.endsWith('/graphql')), hasLength(2));
    expect(
      feeds.paths.where((p) => p.endsWith('/hero-build-stats')),
      hasLength(1),
    );
  });
  test('相同 ID 不同英雄使用不同缓存，跨英雄或不完整响应不入库', () async {
    final a = api.publishedBuilds(1, [1, 2]).resource;
    final b = api.publishedBuilds(1, [2, 1, 1]).resource;
    final c = api.publishedBuilds(2, [1, 2]).resource;
    expect(a.key, b.key);
    expect(a.key, isNot(c.key));
    expect(a.graphQuery, contains('hero_id:1,build_id:2'));
    expect(() => publishedBuildQuery(1, [-1]), throwsArgumentError);
    expect(
      () => publishedBuildQuery(1, List.filled(13, 1)),
      throwsArgumentError,
    );
    expect(
      () => publishedBuildRows({
        'data': {
          'h1b1': [_guide(1)],
        },
      }, a.graphQuery).toList(),
      throwsFormatException,
    );
    expect(
      () => publishedBuildRows({
        'data': {
          'h1b1': [_guide(1, hero: 6)],
          'h1b2': <Object>[],
        },
      }, a.graphQuery).toList(),
      throwsFormatException,
    );
    feeds.invalid = true;
    final result = await first();
    expect(result.fallback, isTrue);
    expect(result.usage, isEmpty);
    expect(result.entries, isNotEmpty);
    expect(
      await api.cache.read(
        api.publishedBuilds(1, List.generate(12, (i) => i + 1)).resource,
      ),
      isNull,
    );
  });
}
