/// 每个语种用独立的官方链接归档。文章编号是 Steam 事件编号，不能按日期猜测。
enum UpdateSource { steam, forum }

final class GameUpdate {
  const GameUpdate({
    required this.source,
    required this.title,
    required this.published,
    required this.text,
    required this.link,
  });
  final UpdateSource source;
  final String title;
  final DateTime published;
  final String text;
  final Uri link;
  bool get chinese => link.query == 'l=schinese';
  Uri get original => link.hasQuery ? Uri.https(link.host, link.path) : link;

  static UpdateSource sourceOf(Uri link) =>
      link.host == 'store.steampowered.com'
      ? UpdateSource.steam
      : UpdateSource.forum;

  static bool allowed(Uri uri) {
    if (uri.scheme != 'https' ||
        uri.hasPort ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      return false;
    }
    return switch (uri.host) {
      'store.steampowered.com' =>
        (!uri.hasQuery ||
                uri.query == 'l=schinese' ||
                uri.query == 'l=english') &&
            RegExp(r'^/news/app/1422450/view/[1-9]\d{0,19}$')
                .hasMatch(uri.path),
      'forums.playdeadlock.com' =>
        !uri.hasQuery &&
            RegExp(r'^/threads/[A-Za-z0-9._-]+\.[0-9]+/?$').hasMatch(uri.path),
      _ => false,
    };
  }
}

abstract interface class JournalStore {
  Future<List<GameUpdate>> read();
  Future<void> save(List<GameUpdate> rows);
}

/// 英文版本目录与 Steam 本地化公告可能先后到达。相同事件只显示一次；
/// Steam 未翻译的公告暂存英文，后续补齐中文时仍能对照阅读。
final class Journal {
  Journal(Iterable<GameUpdate> rows) {
    _entries = {for (final row in rows) row.link: row};
    final timeline = <Uri, GameUpdate>{};
    for (final entry in _entries.values) {
      final id = entry.original;
      if (entry.chinese) _translations[id] = entry;
      final old = timeline[id];
      if (old == null || !entry.link.hasQuery || old.chinese) {
        timeline[id] = entry;
      }
    }
    final ordered = timeline.values.toList()
      ..sort((a, b) => b.published.compareTo(a.published));
    official = List.unmodifiable(ordered);
  }

  late final Map<Uri, GameUpdate> _entries;
  late final List<GameUpdate> official;
  final _translations = <Uri, GameUpdate>{};
  int get chineseCount => _translations.length;
  GameUpdate? operator [](Uri link) => _entries[link];
  GameUpdate? translation(GameUpdate entry) =>
      entry.chinese ? null : _translations[entry.original];

  List<GameUpdate> changes(Iterable<GameUpdate> incoming) =>
      incoming.where((row) {
        final previous = _entries[row.link];
        return previous == null ||
            previous.title != row.title ||
            !previous.published.isAtSameMomentAs(row.published) ||
            previous.text != row.text;
      }).toList();

  Journal merge(List<GameUpdate> incoming) =>
      Journal([..._entries.values, ...incoming]);
}
