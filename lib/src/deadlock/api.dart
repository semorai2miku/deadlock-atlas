import 'dart:isolate';

import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/field_replay.dart';
import 'package:luma/src/atlas/leaderboard.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/atlas/reports.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/atlas/updates.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/deadlock/build_batch.dart';
import 'package:luma/src/deadlock/codec.dart';
import 'package:luma/src/deadlock/leaderboard_codec.dart';
import 'package:luma/src/deadlock/leaderboard_query.dart';
import 'package:luma/src/deadlock/query.dart';
import 'package:luma/src/deadlock/replay_codec.dart';
import 'package:luma/src/deadlock/statistics_codec.dart';
import 'package:luma/src/deadlock/update_feed.dart';
import 'package:luma/src/deadlock/updates_codec.dart';
import 'package:luma/src/l10n/language.dart';

/// 公开响应在写入缓存前完成校验和字段裁减。
final class GameDocuments implements DocumentClient {
  GameDocuments(this.transport);
  final DocumentClient transport;

  @override
  Future<DocumentResponse> fetch(
    PublicResource resource, {
    String? etag,
  }) async {
    final response = await transport.fetch(resource, etag: etag);
    final raw = response.body;
    if (raw == null) return response;
    final path = resource.uri.path;
    final graph = resource.graphQuery;
    final account = resource.uri.queryParameters['account_ids'];
    final language = resource.uri.queryParameters['language'] == 'english'
        ? AppLanguage.en
        : AppLanguage.zh;
    try {
      final body = raw.length > 128 * 1024
          ? await Isolate.run(
              () => compactResponse(
                raw,
                path,
                account,
                language: language,
                graphQuery: graph,
              ),
            )
          : compactResponse(
              raw,
              path,
              account,
              language: language,
              graphQuery: graph,
            );
      return DocumentResponse.modified(
        body,
        etag: response.etag,
        lifetime:
            response.lifetime ??
            (resource.graphQuery != null ? const Duration(hours: 1) : null),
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
  static const streetMap =
      'https://assets-bucket.deadlock-api.com/assets-api-res/images/maps/minimap_midtown_mid.png';

  DeadlockApi(this.cache, {WikiBook? wiki}) : _book = wiki;
  WikiBook? _book;
  AppLanguage _language = AppLanguage.zh;
  AppLanguage get language => _language;
  WikiBook? get wiki => _book?.localized(_language);

  void replaceWiki(WikiBook next) {
    _book = next;
    _catalog = null;
  }

  void useLanguage(AppLanguage next) {
    if (next == _language) return;
    _language = next;
    _catalog = null;
  }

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
  ]) {
    final locale = _language;
    final bundled = route == 'assets/items' || route == 'assets/heroes';
    return Query(
      cache,
      PublicResource(
        Uri.https('api.deadlock-api.com', '/v1/$route', query),
        // 使用独立中文素材缓存键，避免沿用旧版缺少属性的精简文档。
        language: query?['language'] == 'english'
            ? 'en'
            : route.startsWith('assets/')
            ? 'zh-Hans'
            : 'zh-CN',
        // 大型聚合查询在网关回源时可能超过普通请求的 20 秒。
        receiveTimeout:
            route.startsWith('analytics/') ||
                route == 'players/hero-stats' ||
                route == 'assets/ranked-seasons'
            ? const Duration(seconds: 35)
            : null,
      ),
      parse,
      reuseDecoded: route == 'assets/items',
      bundledRevision: bundled ? _book?.revision : null,
      bundled: bundled ? () => _book?.localized(locale).catalog(route) : null,
      needsUpgrade: route == 'assets/items'
          ? (value) => value is ItemCatalog && value.legacy
          : null,
    );
  }

  Query<List<GameUpdate>> updates({required bool chinese}) =>
      Query(cache, UpdateFeed.index(chinese), updatesFrom);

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
    final ids = _accounts(accounts, limit: 24);
    return _profiles(ids);
  }

  /// 匹配与乱斗没有入场段位，全场只补一次近期天梯资料。
  Query<Map<int, PlayerRank>> participantRanks(Iterable<int> accounts) {
    final ids = _accounts(accounts, limit: 24);
    return _get('players/rank', participantRanksFrom, {
      'account_ids': ids.join(','),
    });
  }

  List<int> _accounts(
    Iterable<int> accounts, {
    int limit = LadderFilter.limit,
  }) {
    final ids = accounts.where(PlayerId.valid).toSet().toList()..sort();
    if (ids.isEmpty || ids.length > limit) throw ArgumentError('账号数量无效');
    return ids;
  }

  Query<Map<int, PublicProfile>> _profiles(List<int> ids) {
    return _get(
      'players/steam',
      (json) => ids.length == 1
          ? {ids.single: profileFrom(json)}
          : profilesFrom(json),
      {'account_ids': ids.join(',')},
    );
  }

  Query<List<LadderPeriod>> rankedSeasons() =>
      _get('assets/ranked-seasons', periodsFrom, {'language': 'schinese'});

  Map<String, String> _rankedPeriod(LadderPeriod period) => {
    'game_mode': 'normal',
    'match_mode': 'ranked',
    'min_unix_timestamp': '${period.start}',
    if (period.end case final int end) 'max_unix_timestamp': '${end - 1}',
  };

  QuerySource<LadderPage> leaderboard(
    LadderFilter filter, {
    int scanRounds = 1,
  }) => LadderQuery(
    filter: filter,
    scanRounds: scanRounds,
    regions: ladderRegions,
    scores: (start, take) => _get('analytics/scoreboards/players', ladderFrom, {
      'sort_by': 'rank',
      ..._rankedPeriod(filter.period),
      'min_matches': '${LadderFilter.minimum}',
      if (filter.hero case final int hero) 'hero_id': '$hero',
      if (start > 1) 'start': '$start',
      'limit': '${take + 1}',
    }),
  );

  Query<Map<int, PublicProfile>> ladderProfiles(Iterable<int> accounts) =>
      _profiles(_accounts(accounts));

  Query<Map<int, LadderRegion>> ladderRegions(Iterable<int> accounts) => _get(
    'players/region',
    ladderRegionsFrom,
    {'account_ids': _accounts(accounts).join(',')},
  );

  Query<Map<int, LadderForm>> ladderForms(
    Iterable<int> accounts,
    LadderPeriod period,
  ) => _get('players/hero-stats', ladderFormsFrom, {
    'account_ids': _accounts(accounts).join(','),
    ..._rankedPeriod(period),
  });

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

  Query<Map<int, HeroEntry>> heroes() => _get(
    'assets/heroes',
    _language == AppLanguage.en ? englishHeroesFrom : heroesFrom,
    {'language': _language.pick('schinese', 'english'), 'only_active': 'true'},
  );
  Query<ItemCatalog> items() => _catalog ??= _get(
    'assets/items',
    _language == AppLanguage.en ? englishItemsFrom : itemsFrom,
    {'language': _language.pick('schinese', 'english')},
  );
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

  Query<List<BuildUse>> buildUsage(int hero) => _get(
    'analytics/hero-build-stats',
    (json) => buildUsageFrom(json, hero),
    {'hero_ids': '$hero'},
  );

  /// One fixed read query per batch. Only integer IDs can enter the document.
  Query<List<Guide>> publishedBuilds(int hero, Iterable<int> ids) {
    final sorted = ids.toSet().toList()..sort();
    final query = publishedBuildQuery(hero, sorted);
    return Query(
      cache,
      PublicResource(
        Uri.https('api.deadlock-api.com', '/v1/graphql'),
        graphQuery: query,
      ),
      (json) => guidesFrom(
        json,
        hero,
      ).entries.where((entry) => sorted.contains(entry.id)).toList(),
    );
  }

  Query<Map<int, PublicProfile>> buildAuthors(Iterable<int> accounts) =>
      _profiles(_accounts(accounts, limit: CommunityPage.maxAuthors));

  Query<Map<int, PlayerRank>> authorRanks(Iterable<int> accounts) =>
      _get('players/rank', participantRanksFrom, {
        'account_ids': _accounts(
          accounts,
          limit: CommunityPage.maxAuthors,
        ).join(','),
      });

  Query<CommunityPage> builds(
    int hero, {
    bool newest = false,
    String search = '',
    int start = 0,
  }) {
    final term = search.trim();
    final id = guideId(term);
    if (start < 0 || term.runes.length > 80) throw ArgumentError('出装搜索条件无效');
    return _get(
      'builds',
      (json) => guidesFrom(json, id == null ? hero : null),
      {
        'only_latest': 'true',
        if (id != null)
          'build_id': '$id'
        else ...{
          'hero_id': '$hero',
          'sort_by': newest ? 'updated_at' : 'favorites',
          'sort_direction': 'desc',
          if (term.isNotEmpty) 'search_name': term,
          if (start > 0) 'start': '$start',
        },
        'limit': id == null
            ? '${CommunityPage.size + 1}'
            : '${CommunityPage.size}',
      },
    );
  }

  Query<List<MatchReport>> latest() => _get('matches/metadata', reportsFrom, {
    'include_player_info': 'true',
    'include_player_kda': 'true',
    'game_mode': 'normal',
    'min_duration_s': '900',
    'order_by': 'match_id',
    'order_direction': 'desc',
    'limit': '3',
  });
  Query<FieldReplay> replay(int id) {
    if (id <= 0) throw ArgumentError.value(id, 'id');
    return _get('matches/$id/metadata', (json) => replayFrom(json, id));
  }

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
