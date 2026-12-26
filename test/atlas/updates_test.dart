import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/network.dart';
import 'package:luma/src/atlas/updates.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/updates_codec.dart';

import '../support/sample_feeds.dart';

class _LimitedFeeds extends SampleFeeds {
  bool limited = true;
  @override
  Object sample(Uri uri) {
    if (limited && uri.path == '/x/article/view') return {'code': -509};
    return super.sample(uri);
  }
}

void main() {
  test('正文限频后保留目录并在不同文章间共享退避，等待结束后可重试', () async {
    final feeds = _LimitedFeeds();
    var now = DateTime.utc(2026, 12, 26);
    final api = DeadlockApi(
      ResourceCache(
        MemoryDocuments(),
        GameDocuments(feeds, clock: () => now),
        clock: () => now,
      ),
    );
    final limited = throwsA(
      isA<ResourceFailure>().having(
        (e) => e.kind,
        'kind',
        FailureKind.throttled,
      ),
    );
    await expectLater(api.article(80009).open().last, limited);
    await expectLater(api.article(80001).open(force: true).last, limited);
    expect(feeds.paths, hasLength(1));
    expect((await api.updates(chinese: true).open().last).value, isNotEmpty);
    now = now.add(const Duration(minutes: 6));
    feeds.limited = false;
    expect((await api.article(80009).open().last).value, isNotEmpty);
    expect(feeds.paths, hasLength(3));
  });
  test('日志倒序显示，只请求选中正文，去除富文本和无关字段', () async {
    final sample = SampleFeeds();
    final client = ThumbnailClient(GameDocuments(sample));
    addTearDown(client.close);
    final api = DeadlockApi(ResourceCache(MemoryDocuments(), client));
    final chinese = (await api.updates(chinese: true).open().last).value;
    expect(chinese.first.articleId, 80009);
    expect(chinese.last.articleId, 80001);
    expect(sample.paths, hasLength(1));
    final body = (await api.article(80009).open().last).value;
    expect(body, contains('• '));
    expect(body, isNot(contains('<p>')));
    expect(sample.paths, hasLength(2));
    final official = (await api.updates(chinese: false).open().last).value;
    expect(official.first.source, UpdateSource.steam);
    expect(official.first.text, 'Sample patch');
  });
  test('只允许查看指定专栏内的公开文章，第三方地址和非正常响应不进入缓存', () async {
    final client = ThumbnailClient(GameDocuments(SampleFeeds()));
    addTearDown(client.close);
    for (final query in ['id=1', 'id=881299&foo=1']) {
      await expectLater(
        client.fetch(
          PublicResource(
            Uri.parse(
              'https://api.bilibili.com/x/article/list/web/articles?$query',
            ),
          ),
        ),
        throwsA(isA<ResourceFailure>()),
      );
    }
    for (final link in [
      'https://www.bilibili.com.evil.test/read/cv22',
      'https://www.bilibili.com/read/cv22?redirect=x',
      'https://store.steampowered.com/news/app/123/view/456',
      'file:///abc',
      'https://user@forums.playdeadlock.com/threads/patch.128/',
    ]) {
      expect(GameUpdate.allowed(Uri.parse(link)), isFalse);
    }
    expect(
      () => compactUpdates({'code': -1}, chinese: true),
      throwsFormatException,
    );
    final data = {
      'code': 0,
      'data': {
        'list': {'id': 881299},
        'id': 42,
        'content': '<script>bad</script><p>新闻</p>',
        'other': 'sensitive',
      },
    };
    expect(() => compactArticle(data, 77), throwsFormatException);
    expect(
      jsonEncode(compactArticle(data, 42)),
      jsonEncode({'id': 42, 'text': '新闻'}),
    );
  });
}
