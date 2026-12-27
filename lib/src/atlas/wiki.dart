import 'package:luma/src/l10n/language.dart';

/// 图鉴资料独立于短期网络缓存。只有英雄和物品有随包附带的基础文档。
abstract interface class WikiBook {
  WikiBook localized(AppLanguage language);
  WikiPage? page(String key);
  WikiDocument? catalog(String route);
  Set<String> search(String term);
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
