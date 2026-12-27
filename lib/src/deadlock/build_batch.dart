import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/deadlock/json_fields.dart';

const _fields = '''
fragment GuideFields on Build {
  num_favorites
  hero_build {
    hero_id hero_build_id name description author_account_id
    last_updated_timestamp development_build
    details {
      mod_categories { name description mods { ability_id } optional }
      ability_order { currency_changes { ability_id currency_type delta } }
    }
  }
}
''';

String publishedBuildQuery(int hero, List<int> ids) {
  if (hero < 1 ||
      hero > 0xffffffff ||
      ids.isEmpty ||
      ids.length > CommunityPage.batch ||
      ids.any((id) => id < 1 || id > 0xffffffff)) {
    throw ArgumentError('无效的出装查询');
  }
  final query = StringBuffer(_fields)..writeln('query PopularBuilds {');
  for (final id in ids) {
    query.writeln(
      'h${hero}b$id:hero_builds(where:{hero_id:$hero,build_id:$id,'
      'only_latest:true},limit:1){...GuideFields}',
    );
  }
  return (query..write('}')).toString();
}

/// A successful HTTP response can still be a GraphQL error. Empty arrays
/// represent deleted guides. Never cache a partially failed batch.
Iterable<Json> publishedBuildRows(Object? response, String? query) sync* {
  final root = fields(response);
  final data = fields(root['data']);
  if (query == null ||
      data.isEmpty ||
      (root['errors'] != null && rows(root['errors']).isNotEmpty)) {
    throw const FormatException('无法读取社区出装');
  }
  final aliases = RegExp(
    r'^(h\d+b\d+):hero_builds',
    multiLine: true,
  ).allMatches(query).map((match) => match[1]!).toSet();
  if (aliases.length != data.length || !aliases.containsAll(data.keys)) {
    throw const FormatException('出装批次不完整');
  }
  for (final entry in data.entries) {
    final matches = rows(entry.value);
    if (matches.isEmpty) continue;
    final build = fields(matches.first['hero_build']);
    final hero = positive(build['hero_id']);
    final id = positive(build['hero_build_id']);
    if (matches.length != 1 || entry.key != 'h${hero}b$id') {
      throw const FormatException('社区出装编号不匹配');
    }
    yield matches.single;
  }
}
