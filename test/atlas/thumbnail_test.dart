import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/foundation.dart';
import 'package:luma/network.dart';
import 'package:luma/src/deadlock/api.dart';

import '../support/sample_feeds.dart';

void main() {
  const digest = '0000000000000000000000000000000000000000';
  final avatar = PublicResource(
    Uri.https('avatars.steamstatic.com', '/${digest}_medium.jpg'),
  );

  test('同一公开头像只请求一次，只存图像并使用 HTTP 缓存条件', () async {
    final bytes = [255, 216, 255, ...List.filled(17, 0)];
    var hits = 0;
    final thumbnails = ThumbnailClient(
      SampleFeeds(),
      images: MockClient((req) async {
        hits++;
        expect(req.followRedirects, isFalse);
        if (hits == 2) {
          expect(req.headers['if-none-match'], 'v1');
          return http.Response(
            '',
            304,
            headers: {'cache-control': 'max-age=3600'},
          );
        }
        return http.Response.bytes(
          bytes,
          200,
          headers: {'etag': 'v1', 'cache-control': 'max-age=3600'},
        );
      }),
    );
    addTearDown(thumbnails.close);
    final cache = ResourceCache(MemoryDocuments(), thumbnails);
    await cache.load(avatar);
    final result = await cache.load(avatar);
    expect(jsonDecode(result.document.body), base64Encode(bytes));
    expect(hits, 1);
    await cache.load(avatar, force: true);
    expect(hits, 2);
  });
  test('地图只允许固定地址、PNG 文件头与受限尺寸', () async {
    final header = [
      137,
      80,
      78,
      71,
      13,
      10,
      26,
      10,
      0,
      0,
      0,
      13,
      73,
      72,
      68,
      82,
    ];
    final bodies = [
      [...header, 0, 0, 4, 0, 0, 0, 4, 0],
      [...header, 0, 1, 0, 0, 0, 1, 0, 0],
      [...header, 0, 0, 4, 0, 0, 0, 4, 3],
      [1, 2, 3],
    ];
    final client = ThumbnailClient(
      SampleFeeds(),
      mapImage: DeadlockApi.streetMap,
      images: MockClient((req) async {
        expect(req.followRedirects, isFalse);
        return http.Response.bytes(bodies.removeAt(0), 200);
      }),
    );
    addTearDown(client.close);
    final resource = PublicResource(Uri.parse(DeadlockApi.streetMap));
    await client.fetch(resource);
    await expectLater(
      client.fetch(PublicResource(resource.uri.replace(query: 'unexpected'))),
      throwsA(
        isA<ResourceFailure>().having(
          (e) => e.kind,
          'kind',
          FailureKind.restricted,
        ),
      ),
    );
    for (var i = 0; i < 3; i++) {
      await expectLater(
        client.fetch(resource),
        throwsA(
          isA<ResourceFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.invalid,
          ),
        ),
      );
    }
    expect(bodies, isEmpty);
  });
  test('头像不接受重定向、错误图片、非授权域名或过大响应', () async {
    final responses = [
      http.Response('', 302, headers: {'location': 'https://example.org'}),
      http.Response('invalid image', 200),
      http.Response.bytes(List.filled(1024 * 1024 + 1, 0), 200),
    ];
    final thumbnails = ThumbnailClient(
      SampleFeeds(),
      images: MockClient((req) async => responses.removeAt(0)),
    );
    addTearDown(thumbnails.close);
    for (final url in [
      'https://example.com/${digest}_medium.jpg',
      'https://avatars.steamstatic.com/${digest}_medium.jpg?x=1',
      'https://avatars.steamstatic.com/other.jpg',
    ]) {
      await expectLater(
        thumbnails.fetch(PublicResource(Uri.parse(url))),
        throwsA(
          isA<ResourceFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.restricted,
          ),
        ),
      );
    }
    for (var i = 0; i < 3; i++) {
      await expectLater(
        thumbnails.fetch(avatar),
        throwsA(isA<ResourceFailure>()),
      );
    }
    expect(responses, isEmpty);
  });
}
