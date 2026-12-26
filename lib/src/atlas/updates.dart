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
  });
  final UpdateSource source;
  final String title;
  final DateTime published;
  final String text;
  final Uri link;
  final int? articleId;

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
