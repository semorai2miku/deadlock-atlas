import 'dart:isolate';

import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/atlas/reports.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/atlas/updates.dart';
import 'package:luma/src/deadlock/codec.dart';
import 'package:luma/src/deadlock/json_fields.dart';
import 'package:luma/src/deadlock/query.dart';
import 'package:luma/src/deadlock/statistics_codec.dart';
import 'package:luma/src/deadlock/updates_codec.dart';

/// 公开响应在写入缓存前完成校验和字段裁减。
final class GameDocuments implements DocumentClient {
  GameDocuments(this.transport, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final DateTime Function() _clock;
  DateTime? _nextArticle;
  final DocumentClient transport;

  @override
  Future<DocumentResponse> fetch(
    PublicResource resource, {
    String? etag,
  }) async {
    if (resource.uri.path != '/x/article/view') return _request(resource, etag);
    // 正文限流按接口生效，切换文章不能绕过等待期。目录与比赛请求互不影响。
    final after = _nextArticle;
    final now = _clock();
    if (after != null && after.isAfter(now)) {
      throw ResourceFailure(
        FailureKind.throttled,
        retryAfter: after.difference(now),
      );
    }
    try {
      return await _request(resource, etag);
    } on ResourceFailure catch (error) {
      if (error.kind == FailureKind.throttled) {
        _nextArticle = _clock().add(
          error.retryAfter ?? const Duration(minutes: 5),
        );
      }
      rethrow;
    }
  }

  Future<DocumentResponse> _request(
    PublicResource resource,
    String? etag,
  ) async {
    final response = await transport.fetch(resource, etag: etag);
    final raw = response.body;
    if (raw == null) return response;
    final path = resource.uri.path;
    final article = int.tryParse(resource.uri.queryParameters['id'] ?? '');
    final account = resource.uri.queryParameters['account_ids'];
    try {
      final body = raw.length > 128 * 1024
          ? await Isolate.run(
              () => compactResponse(raw, path, account, articleId: article),
            )
          : compactResponse(raw, path, account, articleId: article);
      return DocumentResponse.modified(
        body,
        etag: response.etag,
        lifetime: response.lifetime,
        age: response.age,
        // 搜索词只在这次请求中使用，候选玩家列表不落库。
        storable: response.storable && !path.endsWith('/steam-search'),
        staleIfError: response.staleIfError,
      );
    } on FormatException {
      throw const ResourceFailure(FailureKind.invalid);
    }
  }
}

final class DeadlockApi {
  DeadlockApi(this.cache);
  Query<ItemCatalog>? _catalog;

  Future<void> clearCache() {
    _catalog = null;
    return cache.clear();
  }

  final ResourceCache cache;

  Query<T> _get<T>(
    String route,
    T Function(Object?) parse, [
    Map<String, String>? query,
  ]) => Query(
    cache,
    PublicResource(
      Uri.https('api.deadlock-api.com', '/v1/$route', query),
      // 使用独立中文素材缓存键，避免沿用旧版缺少属性的精简文档。
      language: route.startsWith('assets/') ? 'zh-Hans' : 'zh-CN',
    ),
    parse,
    reuseDecoded: route == 'assets/items',
  );

  Query<List<GameUpdate>> updates({required bool chinese}) => Query(
    cache,
    PublicResource(
      chinese
          ? Uri.https('api.bilibili.com', '/x/article/list/web/articles', {
              'id': '881299',
            })
          : Uri.https('api.deadlock-api.com', '/v2/patches'),
      language: chinese ? 'zh-CN' : 'en',
    ),
    updatesFrom,
  );

  Query<String> article(int id) => Query(
    cache,
    PublicResource(
      Uri.https('api.bilibili.com', '/x/article/view', {'id': '$id'}),
      language: 'zh-CN',
    ),
    (json) {
      final row = fields(json);
      if (row['id'] != id || row['text'] is! String) {
        throw const FormatException('文章编号不匹配');
      }
      return row['text'] as String;
    },
  );

  Query<MatchHistory> history(int account) => _get(
    'players/$account/match-history',
    (json) => historyFrom(json, account),
  );
  Query<PlayerRank> rank(int account) =>
      _get('players/$account/rank', rankFrom);
  Query<PublicProfile> profile(int account) =>
      _get('players/steam', profileFrom, {'account_ids': '$account'});

  Query<Map<int, PublicProfile>> searchPlayers(String input) {
    final name = input.trim();
    if (name.isEmpty || name.runes.length > 64) throw ArgumentError('昵称长度无效');
    return _get('players/steam-search', profilesFrom, {
      'search_query': name,
      'limit': '12',
      'min_matches_played_last_30d': '0',
    });
  }

  /// 双方一批读取，隐私账号没有返回资料时依然可以查看英雄和战斗数据。
  Query<Map<int, PublicProfile>> participants(Iterable<int> accounts) {
    final ids = accounts.where(PlayerId.valid).toSet().toList()..sort();
    if (ids.isEmpty || ids.length > 24) throw ArgumentError('对局账号数量无效');
    return _get(
      'players/steam',
      (json) => ids.length == 1
          ? {ids.single: profileFrom(json)}
          : profilesFrom(json),
      {'account_ids': ids.join(',')},
    );
  }

  Query<RankDistribution> distribution() =>
      _get('players/rank/distribution', distributionFrom);

  /// 使用素材接口的原始分段徽章。仅知道大段位时不猜测小段位。
  static String? rankIcon(PlayerRank rank, {bool tierOnly = false}) {
    if (rank.tier < 0 || rank.tier > 11) return null;
    if (rank.badge != null && !tierOnly) {
      return 'https://api.deadlock-api.com/v1/assets/ranks/${rank.tier}/${rank.subrank}/image?format=webp';
    }
    final code = rank.tier.toString().padLeft(2, '0');
    return 'https://assets-bucket.deadlock-api.com/assets-api-res/images/ranks/rank${code}_lg.webp';
  }

  /// 只请求当前玩家在一页比赛中的最终统计，乱斗需明确指定。
  Query<Map<int, CombatStats>> combat(int account, Iterable<int> matches) {
    final ids = matches.toSet().toList()..sort();
    if (ids.isEmpty || ids.length > 50 || ids.first < 1) {
      throw ArgumentError.value(ids, 'matches');
    }
    return _get('matches/metadata', combatFrom, {
      'match_ids': ids.join(','),
      'account_ids': '$account',
      'only_filtered_players': 'true',
      'include_player_info': 'true',
      'include_player_final_stats': 'true',
      'game_mode': 'normal,street_brawl',
      'limit': '${ids.length}',
    });
  }

  Query<Map<int, HeroEntry>> heroes() => _get('assets/heroes', heroesFrom, {
    'language': 'schinese',
    'only_active': 'true',
  });
  Query<ItemCatalog> items() =>
      _catalog ??= _get('assets/items', itemsFrom, {'language': 'schinese'});
  Map<String, String> _meta(MetaQuery filter) => {
    'min_unix_timestamp': '${filter.period.minTimestamp}',
    if (filter.period.maxTimestamp case final int t) 'max_unix_timestamp': '$t',
    if (filter.ranks.low case final int badge) 'min_average_badge': '$badge',
    if (filter.ranks.high case final int badge) 'max_average_badge': '$badge',
    'game_mode': 'normal',
    'match_mode': switch (filter.mode) {
      MetaMode.normal => 'ranked,unranked',
      MetaMode.ranked => 'ranked',
      MetaMode.casual => 'unranked',
    },
  };

  Query<List<HeroSample>> heroStats(MetaQuery filter) =>
      _get('analytics/hero-stats', heroSamplesFrom, _meta(filter));

  Query<List<EquipmentSample>> equipmentStats(int hero, MetaQuery filter) =>
      _get('analytics/item-stats', equipmentSamplesFrom, {
        ..._meta(filter),
        'hero_ids': '$hero',
      });

  Query<Map<int, Results>> buildStats(
    int hero,
    SampleWindow period, {
    bool highRank = false,
  }) => _get(
    'analytics/hero-build-stats',
    (json) => buildSamplesFrom(json, hero),
    {
      'min_unix_timestamp': '${period.timestamp}',
      'game_mode': 'normal',
      'match_mode': 'ranked,unranked',
      'hero_ids': '$hero',
      'min_matches': '5',
      if (highRank) 'min_average_badge': '91',
    },
  );

  Query<List<Guide>> builds(
    int hero, {
    SampleWindow? period,
    bool newest = false,
  }) => _get('builds', (json) => guidesFrom(json, hero), {
    'hero_id': '$hero',
    'only_latest': 'true',
    'sort_by': newest ? 'updated_at' : 'weekly_favorites',
    'sort_direction': 'desc',
    'min_unix_timestamp': '${(period ?? SampleWindow()).timestamp}',
    'limit': '30',
  });

  Query<List<MatchReport>> latest() => _get('matches/metadata', reportsFrom, {
    'include_player_info': 'true',
    'include_player_kda': 'true',
    'game_mode': 'normal',
    'min_duration_s': '900',
    'order_by': 'match_id',
    'order_direction': 'desc',
    'limit': '3',
  });
  Query<List<MatchReport>> match(int id) => _get(
    'matches/metadata',
    (data) => reportsFrom(data).where((m) => m.id == id).toList(),
    {
      'match_ids': '$id',
      'game_mode': 'normal,street_brawl',
      'include_player_info': 'true',
      'include_player_final_stats': 'true',
      'include_player_kda': 'true',
      'include_more_info': 'true',
      'include_objectives': 'true',
      'include_mid_boss': 'true',
      'include_player_items': 'true',
      'include_player_death_details': 'true',
      'extra_player_columns':
          'stats.net_worth,stats.time_stamp_s,stats.player_damage',
      'limit': '1',
    },
  );
}
