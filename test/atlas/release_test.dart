import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/release.dart';
import 'package:luma/src/deadlock/release_feed.dart';

class _GitHub implements DocumentClient {
  int requests = 0;
  int? failure;

  @override
  Future<DocumentResponse> fetch(
    PublicResource resource, {
    String? etag,
  }) async {
    expect(
      resource.uri,
      Uri.parse(
        'https://api.github.com/repos/semorai2miku/deadlock-atlas/releases/latest',
      ),
    );
    requests++;
    if (failure case final status?) {
      throw ResourceFailure(FailureKind.unavailable, status: status);
    }
    return DocumentResponse.modified(jsonEncode(_release));
  }
}

const _release = {
  'tag_name': 'v0.7.10',
  'draft': false,
  'prerelease': false,
  'html_url': 'https://example.org/',
  'assets': [
    {
      'name': 'Deadlock-Atlas-0.7.10-Setup-x64.exe',
      'browser_download_url': 'https://example.org/update',
      'state': 'uploaded',
      'size': 135,
    },
    {
      'name': 'Deadlock-Atlas-0.7.10-windows-x64.zip',
      'state': 'starter',
      'size': 0,
    },
    {'name': 'extra.exe', 'state': 'uploaded', 'size': 345},
  ],
};

void main() {
  test('只接受正式版并按数值比较版本', () {
    final version = ReleaseVersion.parse('v0.7.10')!;
    expect(version.compareTo(ReleaseVersion.parse('0.7.9')!), greaterThan(0));
    expect(version.compareTo(ReleaseVersion.parse('0.7.10')!), 0);
    expect(version.compareTo(ReleaseVersion.parse('0.8.0')!), lessThan(0));
    expect(version.compareTo(ReleaseVersion.parse('1.0.0')!), lessThan(0));
    for (final invalid in [
      'v.7.0',
      '01.0.1',
      '1.0.0-beta.2',
      'v1.2.3/test',
      'v1.2.3+8',
      'v1.2.65536',
      'v1.2.3\n',
    ]) {
      expect(ReleaseVersion.parse(invalid), isNull, reason: invalid);
    }
    for (final k in ['draft', 'prerelease']) {
      expect(AppRelease.fromJson({..._release, k: true}), isNull);
    }
    expect(
      () =>
          AppRelease.fromJson({..._release, 'tag_name': 'v1.1.2/../../other'}),
      throwsFormatException,
    );
  });
  test('只接受精确项目地址，忽略响应里的外站链接及未传完的文件', () {
    final release = AppRelease.fromJson(_release)!;
    expect(release.files, {ReleaseFile.setup});
    expect(
      release.download(ReleaseFile.setup).toString(),
      'https://github.com/semorai2miku/deadlock-atlas/releases/download/v0.7.10/Deadlock-Atlas-0.7.10-Setup-x64.exe',
    );
    for (final url in [
      release.page,
      release.download(ReleaseFile.setup),
      Project.bilibili,
      Project.github,
      Project.ui,
      Project.source,
    ]) {
      expect(Project.allows(url), isTrue);
    }
    for (final url in [
      'https://github.com.evil.org/semorai2miku',
      'http://github.com/semorai2miku',
      'https://github.com/a/deadlock-atlas/releases/tag/v0.7.10',
      'https://example.org/',
      '${release.page}?goto=site',
      '${release.download(ReleaseFile.setup)}.cmd',
      '${Project.releases}/download/v0.7.10/Deadlock-Atlas-0.7.9-Setup-x64.exe',
      'https://github.com@evil.test/semorai2miku',
    ]) {
      expect(Project.allows(Uri.parse(url)), isFalse, reason: url);
    }
  });
  test('并发检查共享同一次请求，未发布和服务异常有独立结果，可重新检查', () async {
    final github = _GitHub();
    final feed = ReleaseFeed(github);
    final first = feed.check();
    expect(identical(first, feed.check()), isTrue);
    expect((await first)?.tag, 'v0.7.10');
    expect(github.requests, 1);
    github.failure = 404;
    expect(await feed.check(), isNull);
    github.failure = 503;
    await expectLater(feed.check(), throwsA(isA<ResourceFailure>()));
    github.failure = null;
    expect((await feed.check())?.tag, 'v0.7.10');
    expect(github.requests, 4);
  });
  test('共享网络用完匿名配额时只接受同仓库正式发布页，不能推测附件', () async {
    final github = _GitHub()..failure = 403;
    Future<AppRelease?> locate(String suffix) => ReleaseFeed(
      github,
      redirect: (resource) async {
        expect(
          resource.uri.toString(),
          'https://github.com/semorai2miku/deadlock-atlas/releases/latest',
        );
        return Uri.parse(
          'https://github.com/semorai2miku/deadlock-atlas/releases$suffix',
        );
      },
    ).check();
    final current = await locate('/tag/v0.7.10');
    expect(current?.tag, 'v0.7.10');
    expect(current?.files, isEmpty);
    expect(await locate(''), isNull);
    for (final suffix in [
      '/tag/v1.0.0-beta',
      '/tag/v2.0.1?next=other',
      '/download/v0.7.10/Deadlock-Atlas-0.7.10-Setup-x64.exe',
    ]) {
      await expectLater(locate(suffix), throwsA(isA<ResourceFailure>()));
    }
  });
}
