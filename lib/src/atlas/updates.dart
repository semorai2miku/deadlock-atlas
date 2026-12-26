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
    _translations = {};
    final times = <int, List<GameUpdate>>{};
    for (final entry in official) {
      (times[_minute(entry.published)] ??= []).add(entry);
    }
    for (final entry in chinese) {
      final at = _origin(entry.articleText);
      if (at == null) continue;
      final candidates = times[_minute(at)];
      if (candidates != null && candidates.length == 1) {
        _translations.putIfAbsent(candidates.single.link, () => entry);
      }
    }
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

  static int _minute(DateTime at) =>
      at.millisecondsSinceEpoch ~/ Duration.millisecondsPerMinute;
  static final _stamp = RegExp(
    r'(?:更新时间|更新日期|更新于)[：:\s]*(\d{4})[年.\-/](\d{1,2})[月.\-/](\d{1,2})日?\s+(\d{1,2})[:：](\d{2})\s*[（(]?北京时间',
  );

  /// 专栏明确标出北京时间时，才把译文挂到对应的官方公告。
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
