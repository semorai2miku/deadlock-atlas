import 'dart:isolate';

import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/deadlock/codec.dart';
import 'package:luma/src/deadlock/query.dart';

/// 公开响应在写入缓存前完成校验和字段裁减。
final class GameDocuments implements DocumentClient {
  const GameDocuments(this.transport);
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
    final account = resource.uri.queryParameters['account_ids'];
    try {
      final body = raw.length > 128 * 1024
          ? await Isolate.run(() => compactResponse(raw, path, account))
          : compactResponse(raw, path, account);
      return DocumentResponse.modified(
        body,
        etag: response.etag,
        lifetime: response.lifetime,
        age: response.age,
        storable: response.storable,
        staleIfError: response.staleIfError,
      );
    } on FormatException {
      throw const ResourceFailure(FailureKind.invalid);
    }
  }
}

final class DeadlockApi {
  const DeadlockApi(this.cache);
  final ResourceCache cache;

  Query<T> _get<T>(
    String route,
    T Function(Object?) parse, [
    Map<String, String>? query,
  ]) => Query(
    cache,
    PublicResource(
      Uri.https('api.deadlock-api.com', '/v1/$route', query),
      language: 'zh-CN',
    ),
    parse,
  );

  Query<MatchHistory> history(int account) => _get(
    'players/$account/match-history',
    (json) => historyFrom(json, account),
  );
  Query<PlayerRank> rank(int account) =>
      _get('players/$account/rank', rankFrom);
  Query<String> name(int account) => _get(
    'players/steam',
    (json) => plain(fields(json)['name']),
    {'account_ids': '$account'},
  );

  Query<Map<int, HeroEntry>> heroes() => _get('assets/heroes', heroesFrom, {
    'language': 'schinese',
    'only_active': 'true',
  });
  Query<ItemCatalog> items() =>
      _get('assets/items', itemsFrom, {'language': 'schinese'});
  Query<List<Guide>> builds(int hero) =>
      _get('builds', (json) => guidesFrom(json, hero), {
        'hero_id': '$hero',
        'only_latest': 'true',
        'sort_by': 'weekly_favorites',
        'sort_direction': 'desc',
        'limit': '8',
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
      'include_player_info': 'true',
      'include_player_final_stats': 'true',
      'include_player_kda': 'true',
      'limit': '1',
    },
  );
}
