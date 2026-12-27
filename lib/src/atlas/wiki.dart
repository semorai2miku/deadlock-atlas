import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/l10n/language.dart';

/// 同一版 WIKI 的双语页面、主题和离线数据始终一起切换。
abstract interface class WikiBook {
  int get revision;
  List<WikiTopic> topics(WikiChapter chapter);
  WikiBook localized(AppLanguage language);
  WikiPage? page(String key);
  WikiDocument? catalog(String route);
  Set<String> search(String term);

  /// 同一条规则用于同步前校验与本地读取。早期版次没有地图。
  static FieldMap? parseMap(int revision, Object? data) {
    if (data == null && revision < 2026122702) return null;
    return FieldMap.parse(data);
  }
}

enum WikiCheck { current, updated, unavailable }

enum WikiChapter { combat, map, match }

typedef WikiParagraph = ({String heading, String body});

typedef WikiExercise = ({
  String question,
  List<String> choices,
  int answer,
  String reason,
});

final class WikiTopic {
  WikiTopic({
    required this.id,
    required this.title,
    required this.lead,
    required this.parts,
    required this.sources,
    this.exercise,
  });

  final String id;
  final String title;
  final String lead;
  final List<WikiParagraph> parts;
  final List<WikiPage> sources;
  final WikiExercise? exercise;

  late final String _index = [
    title,
    lead,
    for (final source in sources) source.title,
    if (exercise case final entry?) ...[
      entry.question,
      ...entry.choices,
      entry.reason,
    ],
    for (final p in parts) ...[p.heading, p.body],
  ].join('\n').toLowerCase();

  bool matches(String term) => _index.contains(term.trim().toLowerCase());
}

typedef WikiDocument = ({String body, DateTime updatedAt});

typedef WikiWeapon = ({String name, String note, bool singleHit, bool canCrit});

enum MetricTone { neutral, weapon, vitality, spirit }

final class WikiMetric {
  const WikiMetric({
    this.key = '',
    this.computed = false,
    required this.label,
    required this.value,
    this.detail = '',
    this.tone = MetricTone.neutral,
  });

  final String key;
  final bool computed;
  final String label;
  final String value;
  final String detail;
  final MetricTone tone;
}

final class WikiPage {
  const WikiPage({
    required this.revision,
    required this.title,
    this.summary = '',
    this.weapon,
    this.notes = const [],
    this.tags = const [],
    this.traits = const [],
    this.headers = const [],
    this.hidden = const [],
    this.values = const [],
  });

  final int revision;
  final String title;
  final String summary;
  final WikiWeapon? weapon;
  final List<String> notes;
  final List<String> tags;
  final List<String> traits;
  final List<WikiMetric> headers;
  final List<String> hidden;
  final List<WikiMetric> values;

  Uri get original => Uri.https('deadlock.wiki', '/index.php', {
    'title': title,
    'oldid': '$revision',
  });
  static final license = Uri.https(
    'creativecommons.org',
    '/licenses/by-nc-sa/4.0/deed.zh-hans',
  );

  static bool allowed(Uri uri) {
    if (uri == license) return true;
    final title = uri.queryParameters['title'];
    final id = int.tryParse(uri.queryParameters['oldid'] ?? '');
    if (title == null || title.isEmpty || id == null || id <= 0) return false;
    return uri == WikiPage(title: title, revision: id).original;
  }
}
