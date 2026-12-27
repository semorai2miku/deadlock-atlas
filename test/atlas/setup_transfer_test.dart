import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/src/app/setup_transfer.dart';
import 'package:luma/src/atlas/release.dart';

void main() {
  const name = 'Deadlock-Atlas-1.2.3-Setup-x64.exe';
  final bytes = utf8.encode('isolated installer sample');
  final digest = sha256.convert(bytes).toString();
  AppRelease release({String? checksum, int? length}) => AppRelease.fromJson({
    'tag_name': 'v1.2.3',
    'draft': false,
    'prerelease': false,
    'assets': [
      {
        'name': name,
        'state': 'uploaded',
        'size': length ?? bytes.length,
        'digest': 'sha256:${checksum ?? digest}',
        'browser_download_url': 'https://untrusted.example/test',
      },
    ],
  })!;
  late Directory staging;
  setUp(
    () async =>
        staging = await Directory.systemTemp.createTemp('transfer-test-'),
  );
  tearDown(() async => staging.delete(recursive: true));

  test('只下载对应版本的安装包，验证长度和摘要后交给宿主', () async {
    final requests = <Uri>[];
    final progress = <double?>[];
    final build = release();
    const target = 'https://release-assets.githubusercontent.com/file';
    var opened = 0;
    final job = WindowsSetupTransfer(
      (file, uri, hash) async {
        expect(await file.readAsBytes(), bytes);
        expect(uri, build.download(ReleaseFile.setup));
        expect(hash, digest);
        opened++;
        return true;
      },
      temporary: staging,
      client: MockClient((request) async {
        requests.add(request.url);
        expect(request.followRedirects, isFalse);
        return requests.length == 1
            ? http.Response('', 302, headers: {'location': target})
            : http.Response.bytes(bytes, 200);
      }),
    );
    await job.install(build, progress.add);
    expect(requests, [build.download(ReleaseFile.setup), Uri.parse(target)]);
    expect(progress.last, 1);
    expect(opened, 1);
  });

  for (final scenario in [
    'digest',
    'length',
    'redirect',
    'downgrade',
    'oversize',
    'error',
    'cancel',
  ]) {
    test('拒绝无效、未完成或取消的更新 $scenario', () async {
      var launched = false;
      final job = WindowsSetupTransfer(
        (_, _, _) async => launched = true,
        temporary: staging,
        client: MockClient(
          (request) async => switch (scenario) {
            'redirect' => http.Response(
              '',
              302,
              headers: {'location': 'https://github.com.invalid/x.exe'},
            ),
            'downgrade' => http.Response(
              '',
              302,
              headers: {'location': 'http://github.com/x.exe'},
            ),
            'error' => http.Response('', 500),
            _ => http.Response.bytes(bytes, 200),
          },
        ),
      );
      final build = release(
        checksum: scenario == 'digest' ? '0' * 64 : null,
        length: switch (scenario) {
          'length' => bytes.length + 1,
          'oversize' => 129 * 1024 * 1024,
          _ => bytes.length,
        },
      );
      await expectLater(
        job.install(build, (_) {
          if (scenario == 'cancel') job.cancel();
        }),
        throwsA(switch (scenario) {
          'cancel' => SetupFailure.cancelled,
          'error' => SetupFailure.network,
          _ => SetupFailure.invalid,
        }),
      );
      expect(launched, isFalse);
      expect(staging.listSync(), isEmpty);
    });
  }

  test('缺少接口摘要时仅接受同标签唯一的安装包校验项', () async {
    final build = AppRelease.fromPage(release().page)!;
    for (final count in [0, 1, 2]) {
      var launched = 0;
      final transfer = WindowsSetupTransfer(
        (_, _, _) async {
          launched++;
          return true;
        },
        temporary: staging,
        client: MockClient((request) async {
          if (request.url == build.checksums) {
            final records = '$digest  $name\r\n' * count;
            return http.Response('$digest  $name.zip\r\n$records', 200);
          }
          return http.Response.bytes(bytes, 200);
        }),
      );
      final job = transfer.install(build, (_) {});
      if (count == 1) {
        await job;
        expect(launched, 1);
      } else {
        await expectLater(job, throwsA(SetupFailure.invalid));
        expect(launched, 0);
      }
    }
  });
}
