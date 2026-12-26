/// 每条日志仅保存公开来源和纯文本，原文由用户选择后交给系统浏览器。
enum UpdateSource { bilibili, steam, forum }

final class GameUpdate {
  const GameUpdate({
    required this.source,
    required this.title,
    required this.published,
    required this.text,
    required this.link,
    this.articleId,
    this.articleText,
  });
  final UpdateSource source;
  final String title;
  final DateTime published;
  final String text;
  final Uri link;
  final int? articleId;
  final String? articleText;
  bool get chinese => source == UpdateSource.bilibili;
  String get content => articleText ?? text;
  bool get complete => !chinese || articleText != null;
  String get heading => title.replaceFirst('【更新日志】', '').trim();

  GameUpdate withArticle(String body) => GameUpdate(
    source: source,
    title: title,
    published: published,
    text: text,
    link: link,
    articleId: articleId,
    articleText: body,
  );

  static UpdateSource sourceOf(Uri link) => switch (link.host) {
    'www.bilibili.com' => UpdateSource.bilibili,
    'store.steampowered.com' => UpdateSource.steam,
    _ => UpdateSource.forum,
  };

  static bool allowed(Uri uri) {
    if (uri.scheme != 'https' ||
        uri.hasPort ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return false;
    }
    return switch (uri.host) {
      'www.bilibili.com' => RegExp(
        r'^/read/(cv[1-9]\d{0,12}|readlist/rl881299)/?$',
      ).hasMatch(uri.path),
      'store.steampowered.com' => RegExp(
        r'^/news/app/1422450/view/[0-9]+/?$',
      ).hasMatch(uri.path),
      'forums.playdeadlock.com' => RegExp(
        r'^/threads/[A-Za-z0-9._-]+\.[0-9]+/?$',
      ).hasMatch(uri.path),
      _ => false,
    };
  }
}

/// 公告归档独立于网络缓存。同一链接的摘要更新不能清掉已有正文。
abstract interface class JournalStore {
  Future<List<GameUpdate>> read();
  Future<void> save(List<GameUpdate> rows);
}

/// 两个来源的条数和标题都不相同，不能按索引或发布日期配对。
final class Journal {
  Journal(Iterable<GameUpdate> rows) {
    _entries = {for (final row in rows) row.link: row};
    final ordered = _entries.values.toList()
      ..sort((a, b) => b.published.compareTo(a.published));
    official = List.unmodifiable(ordered.where((e) => !e.chinese));
    chinese = List.unmodifiable(ordered.where((e) => e.chinese));
    _translations = _matchTranslations();
  }

  late final Map<Uri, GameUpdate> _entries;
  late final List<GameUpdate> official;
  late final List<GameUpdate> chinese;
  late final Map<Uri, GameUpdate> _translations;

  GameUpdate? operator [](Uri link) => _entries[link];
  GameUpdate? translation(GameUpdate entry) => _translations[entry.link];

  bool get needsChinese {
    final date = official.firstOrNull?.published;
    if (date == null) return false;
    final completed = chinese.where((e) => e.complete).firstOrNull;
    return completed == null || completed.published.isBefore(date);
  }

  /// 目录通常会重复返回整页旧记录。摘要没有带正文时，已有的本地正文依然有效。
  List<GameUpdate> changes(Iterable<GameUpdate> incoming) => incoming.where((
    row,
  ) {
    final previous = _entries[row.link];
    return previous == null ||
        previous.title != row.title ||
        !previous.published.isAtSameMomentAs(row.published) ||
        previous.text != row.text ||
        previous.articleId != row.articleId ||
        (row.articleText != null && previous.articleText != row.articleText);
  }).toList();

  Journal merge(List<GameUpdate> incoming) => Journal([
    ..._entries.values,
    for (final row in incoming)
      if ((row.complete ? null : _entries[row.link]?.articleText)
          case final String body)
        row.withArticle(body)
      else
        row,
  ]);

  // 时间或标题日期重复时不猜测。同一次更新可以对照阅读，其他文章仍在中文目录中。
  static Map<K, GameUpdate?> _uniqueBy<K extends Object>(
    List<GameUpdate> rows,
    K? Function(GameUpdate) keyOf,
  ) {
    final result = <K, GameUpdate?>{};
    for (final entry in rows) {
      final key = keyOf(entry);
      if (key == null) continue;
      result[key] = result.containsKey(key) ? null : entry;
    }
    return result;
  }

  Map<Uri, GameUpdate> _matchTranslations() {
    final result = <Uri, GameUpdate>{};
    // 目录摘要可能已经带有更新时间，正文限频时仍然可以从官方页查看对应的中文摘要。
    final stamps = {
      for (final article in chinese)
        article.link: _origin(article.articleText) ?? _origin(article.text),
    };
    final announcements = _uniqueBy(official, (row) => _minute(row.published));
    final articles = _uniqueBy(chinese, (row) {
      final at = stamps[row.link];
      return at == null ? null : _minute(at);
    });
    for (final pair in announcements.entries) {
      final original = pair.value;
      final article = articles[pair.key];
      if (original != null && article != null) result[original.link] = article;
    }

    // 早期专栏只在标题中标注版本日。官方标题日期可能与本地发布日期相差一天。
    final patches = _uniqueBy(official, _titleDate);
    final editions = _uniqueBy(chinese, _titleDate);
    for (final (index, original) in official.indexed) {
      if (result.containsKey(original.link)) continue;
      final date = _titleDate(original);
      if (date == null || patches[date] == null) continue;
      final article = editions[date];
      if (article == null || stamps[article.link] != null) continue;
      final delay = article.published.difference(original.published);
      if (delay.isNegative || delay >= const Duration(days: 2)) continue;
      if (index > 0 &&
          !article.published.isBefore(official[index - 1].published)) {
        continue;
      }
      result[original.link] = article;
    }
    return result;
  }

  static final _officialDate = RegExp(
    r'(?:^|\s)(\d{1,2})-(\d{1,2})-(20\d{2})(?!\d)',
  );
  static final _columnDate = RegExp(
    r'(?:^|[^\d.])((?:20)?\d{2})\.(\d{1,2})\.(\d{1,2})(?![\d.])',
  );

  static DateTime? _titleDate(GameUpdate row) {
    final pattern = row.chinese ? _columnDate : _officialDate;
    final matches = pattern.allMatches(row.title);
    if (matches.length != 1) return null;
    final match = matches.single;
    int part(int i) => int.parse(match[i]!);
    final y = part(row.chinese ? 1 : 3);
    final m = part(row.chinese ? 2 : 1);
    final d = part(row.chinese ? 3 : 2);
    final date = DateTime.utc(y < 100 ? 2000 + y : y, m, d);
    if (date.month != m || date.day != d) return null;
    return date;
  }

  static int _minute(DateTime at) =>
      at.millisecondsSinceEpoch ~/ Duration.millisecondsPerMinute;
  static final _stamp = RegExp(
    r'(?:更新时间|更新日期|更新于)[：:\s]*(\d{4})[年.\-/](\d{1,2})[月.\-/](\d{1,2})日?\s+(\d{1,2})[:：](\d{2})\s*[（(]?北京时间',
  );

  /// 优先使用专栏明确标注的北京时间，与官方发布时间统一到 UTC。
  static DateTime? _origin(String? text) {
    if (text == null) return null;
    final match = _stamp.firstMatch(
      text.length > 220 ? text.substring(0, 220) : text,
    );
    if (match == null) return null;
    int part(int index) => int.parse(match[index]!);
    final local = DateTime.utc(part(1), part(2), part(3), part(4), part(5));
    if (local.month != part(2) ||
        local.day != part(3) ||
        local.hour != part(4) ||
        local.minute != part(5)) {
      return null;
    }
    return local.subtract(const Duration(hours: 8));
  }
}
