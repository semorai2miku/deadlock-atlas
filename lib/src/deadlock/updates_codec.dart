import 'package:luma/src/atlas/updates.dart';
import 'package:luma/src/deadlock/json_fields.dart';

String _reading(Object? value) {
  if (value is! String) return '';
  return plain(
        value
            .replaceAll(
              RegExp(
                r'<(script|style)\b[^>]*>.*?</\1>',
                caseSensitive: false,
                dotAll: true,
              ),
              '',
            )
            .replaceAll(
              RegExp(r'</(?:li|p|div|h[1-6]|tr)>', caseSensitive: false),
              '\n',
            )
            .replaceAll(RegExp(r'<li\b[^>]*>', caseSensitive: false), '• '),
      )
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll(RegExp(r' *\n *'), '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

/// Steam 的公告正文为 BBCode。只保留文字与段落，不加载嵌入媒体或外链。
String _steamText(String body) => _reading(
  body
      .replaceAll(
        RegExp(
          r'\[img(?:\s[^\]]*)?\].*?\[/img\]',
          caseSensitive: false,
          dotAll: true,
        ),
        '',
      )
      .replaceAll(
        RegExp(
          r'\[/?(?:p|h[1-6]|list|olist|br)(?:[ =][^\]]*)?\]',
          caseSensitive: false,
        ),
        '\n',
      )
      .replaceAll('[*]', '\n• ')
      .replaceAll(
        RegExp(
          r'\[/?(?:b|i|u|strike|url|img|color|quote|spoiler|code)(?:[ =][^\]]*)?\]',
          caseSensitive: false,
        ),
        '',
      )
      .replaceAll(RegExp(r'[\u200b\ufeff]'), ''),
);

List<Json> compactSteamNews(Object? json) {
  final events = rows(fields(json)['events']);
  final output = <Json>[];
  final validId = RegExp(r'^[1-9]\d{0,19}$');
  final hasChinese = RegExp(r'[\u3400-\u9fff]');
  for (final event in events) {
    final body = fields(event['announcement_body']);
    final id = event['gid'];
    final language = body['language'];
    if (event['appid'] != 1422450 ||
        body['clanid'] != '45164767' ||
        id is! String ||
        !validId.hasMatch(id) ||
        body['event_gid'] != id ||
        body['hidden'] != 0 ||
        body['banned'] != 0 ||
        (language != 6 && language != 0)) {
      continue;
    }
    final title = plain(body['headline']);
    final time = instant(body['posttime']);
    final content = body['body'];
    if (title.isEmpty || content is! String || time == null) continue;
    final text = _steamText(content);
    // 有的条目只翻译了标题，阅读器应按正文实际语言标注。
    final zh = language == 6 && hasChinese.hasMatch(text);
    final link = Uri.https(
      'store.steampowered.com',
      '/news/app/1422450/view/$id',
      {'l': zh ? 'schinese' : 'english'},
    );
    if (!GameUpdate.allowed(link)) continue;
    output.add({
      'title': title,
      'time': time.toIso8601String(),
      'link': '$link',
      'text': text,
    });
  }
  if (output.isEmpty) throw const FormatException('没有可识别的 Steam 公告');
  return output;
}

List<Json> compactUpdates(Object? json) {
  final output = <Json>[];
  for (final row in rows(json)) {
    final title = plain(row['title']);
    final date = instant(row['pub_date']);
    if (title.isEmpty || date == null) continue;
    final link = Uri.tryParse(plain(row['link']));
    if (link == null || link.hasQuery || !GameUpdate.allowed(link)) continue;
    output.add({
      'title': title,
      'time': date.toIso8601String(),
      'link': '$link',
      'text': _reading(row['content']),
    });
  }
  if (output.isEmpty) throw const FormatException('没有可识别的更新');
  return output;
}

List<GameUpdate> updatesFrom(Object? value) {
  final unique = <Uri, GameUpdate>{};
  for (final row in rows(value)) {
    final link = Uri.tryParse(plain(row['link']));
    final date = instant(row['time']);
    if (link == null || !GameUpdate.allowed(link) || date == null) continue;
    unique[link] = GameUpdate(
      source: GameUpdate.sourceOf(link),
      title: plain(row['title']),
      published: date,
      text: row['text'] is String ? row['text'] as String : '',
      link: link,
    );
  }
  return unique.values.toList()
    ..sort((a, b) => b.published.compareTo(a.published));
}
