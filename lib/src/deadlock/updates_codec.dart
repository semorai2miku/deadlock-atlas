import 'package:luma/foundation.dart';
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

Json _success(Object? json) {
  final root = fields(json);
  if (root['code'] == -509) {
    // 部分请求 HTTP 为 200，限流信息却在响应体里。该响应没有给出重试时间。
    throw const ResourceFailure(
      FailureKind.throttled,
      retryAfter: Duration(minutes: 5),
    );
  }
  final data = fields(root['data']);
  if (root['code'] != 0 || data.isEmpty) throw const FormatException('专栏暂不可用');
  return data;
}

List<Json> compactUpdates(Object? json, {required bool chinese}) {
  final list = chinese ? _success(json)['articles'] : json;
  final output = <Json>[];
  for (final row in rows(list)) {
    final title = plain(row['title']);
    final date = instant(chinese ? row['publish_time'] : row['pub_date']);
    if (title.isEmpty || date == null) continue;
    if (chinese &&
        (row['only_fans'] == true ||
            row['only_fans'] == 1 ||
            row['private_pub'] == true ||
            row['private_pub'] == 1)) {
      continue;
    }
    final id = chinese ? number(row['id']) : null;
    if (chinese && (id == null || id <= 0)) continue;
    final link = Uri.tryParse(
      chinese ? 'https://www.bilibili.com/read/cv$id' : plain(row['link']),
    );
    if (link == null || !GameUpdate.allowed(link)) continue;
    output.add({
      'title': title,
      'time': date.toIso8601String(),
      'link': '$link',
      'text': _reading(chinese ? row['summary'] : row['content']),
      'id': ?id,
    });
  }
  if (output.isEmpty && list is List && list.isNotEmpty) {
    throw const FormatException('没有可识别的更新');
  }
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
      articleId: number(row['id']),
    );
  }
  return unique.values.toList()
    ..sort((a, b) => b.published.compareTo(a.published));
}

Json compactArticle(Object? json, int? requested) {
  final data = _success(json);
  final article = _reading(data['content']);
  if (requested == null ||
      data['id'] != requested ||
      article.isEmpty ||
      data['private_pub'] == 1 ||
      data['only_fans'] == true ||
      data['only_fans'] == 1 ||
      data['private_pub'] == true ||
      fields(data['list'])['id'] != 881299) {
    throw const FormatException('正文不可用');
  }
  return {'id': requested, 'text': article};
}
