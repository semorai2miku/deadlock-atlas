import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart'
    show MethodCall, MethodChannel, PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/app/steam_draft.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/private_build.dart';
import 'package:luma/src/deadlock/drafts/append_draft.dart';
import 'package:luma/src/deadlock/drafts/build_cache.dart';
import 'package:luma/src/deadlock/drafts/hero_build_wire.dart';
import 'package:luma/src/deadlock/drafts/kv_container.dart';
import 'package:luma/src/deadlock/drafts/lz4_block.dart';
import 'package:luma/src/l10n/language.dart';

import '../support/build_fixture.dart';

const _hero = HeroEntry(
  id: 72,
  name: 'Billy',
  alias: '',
  card: null,
  icon: null,
  skills: ['bat'],
);
final _catalog = ItemCatalog([
  for (final id in [1, 2, 3, 0xfffffff0])
    ItemEntry(
      id: id,
      key: id == 3 ? 'bat' : 'item$id',
      name: '',
      image: null,
      description: '',
      category: '',
      cost: 800,
      inShop: id != 3,
      isAbility: id == 3,
    ),
]);
PrivateBuild _build({
  String name = '比利',
  List<int> items = const [1, 0xfffffff0],
  List<GuideStep> order = const [
    (skill: 3, cost: 0),
    (skill: 3, cost: 1),
    (skill: 3, cost: 2),
    (skill: 3, cost: 5),
  ],
}) => PrivateBuild.fromGuide(
  SavedGuide(72, -5, name, 'DO NOT EXPORT', [
    GuideSection('装备', items, '', optional: true),
    const GuideSection('备选', [], ''),
  ], steps: order),
  _hero,
  _catalog,
  AppLanguage.zh,
);

Uint8List _append(Uint8List bytes, String name) =>
    appendDraft(bytes, _build(name: name), account: 42, timestamp: 1800000000);

Matcher _failure(DraftIssue expected) =>
    isA<DraftFailure>().having((e) => e.issue, 'issue', expected);

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('dev.semorai.luma/steam');
  const gateway = SteamDraftGateway();
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('Windows 通道只在确认后提交原始快照、新文件和当前账号', () async {
    final before = sampleBuildFile(compressed: true);
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'readBuilds' ? [42, before] : null;
    });
    final ready = await gateway.prepare(_build());
    expect(ready.account, 42);
    expect(calls.map((c) => c.method), ['readBuilds']);
    await ready.commit();
    expect(calls.last.method, 'commitBuilds');
    final args = calls.last.arguments as List;
    expect(args.take(2), [42, before]);
    final parsed = BuildCache.read(args[2] as Uint8List);
    expect(parsed.drafts.map(draftIdentity).single, (
      id: 3,
      hero: 72,
      account: 42,
      name: '比利',
    ));
    expect(calls, hasLength(2));
  });

  test('通道传递状态变化、文件格式及未安装错误', () async {
    await expectLater(
      gateway.prepare(_build()),
      throwsA(_failure(DraftIssue.unsupported)),
    );
    for (final issue in [
      DraftIssue.accountChanged,
      DraftIssue.running,
      DraftIssue.changed,
    ]) {
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'readBuilds') return [42, sampleBuildFile()];
        throw PlatformException(code: issue.name);
      });
      final pending = await gateway.prepare(_build());
      await expectLater(pending.commit(), throwsA(_failure(issue)));
    }
    for (final reply in [
      [0, sampleBuildFile()],
      [42, Uint8List(4)],
      [1],
    ]) {
      messenger.setMockMethodCallHandler(channel, (call) async => reply);
      await expectLater(
        gateway.prepare(_build()),
        throwsA(_failure(DraftIssue.unsupported)),
      );
    }
  });

  for (final compressed in [false, true]) {
    for (final empty in [false, true]) {
      test('私人出装只追加，保留原分组和 ID，LZ4=$compressed 空文件=$empty', () {
        final input = sampleBuildFile(compressed: compressed, empty: empty);
        final original = Uint8List.fromList(input);
        final once = _append(input, '比利');
        expect(input, orderedEquals(original));
        final twice = _append(once, 'Billy');
        final output = BuildCache.read(twice);
        expect(output.lastIds, [2]);
        expect(output.drafts.map(draftIdentity), [
          (id: 3, hero: 72, account: 42, name: '比利'),
          (id: 4, hero: 72, account: 42, name: 'Billy'),
        ]);
        final blobs = KvBuildContainer.read(twice).blobs;
        expect(blobs, hasLength(empty ? 2 : 4));
        if (!empty) {
          expect(blobs.first, [1, 2, 3, 4, 5, 6]);
          expect(blobs.last, [1, 2, 3, 4, 5, 6]);
        }
        expect(
          () => _append(twice, '  billy '),
          throwsA(_failure(DraftIssue.duplicate)),
        );
      });
    }
  }

  test('草稿不含笔记和原始 ID，保留顺序、无符号物品、可选分组及负数加点', () {
    final bytes = encodeDraft(_build(), account: 42, id: 2, timestamp: 123);
    final hex = bytes.map((n) => n.toRadixString(16).padLeft(2, '0')).join();
    expect(latin1.decode(bytes), isNot(contains('DO NOT EXPORT')));
    expect(hex, contains('08021048182a207b2a06e6af94e588a9320038064000'));
    expect(hex, contains('0a0208010a0608f0ffffff0f1206e8a385e5a4871a00'));
    expect(hex, contains('25000016443001'));
    expect(hex, contains('0803100218ffffffffffffffffff01'));
    expect(hex, contains('0803100118fbffffffffffffffff01'));
  });

  test('LZ4 能跨帧和自身重叠复制，但不允许越界', () {
    final b = Uint8List(13);
    decodeLz4Block(Uint8List.fromList([0x20, 65, 66]), b, 0, 2);
    decodeLz4Block(
      Uint8List.fromList([2, 2, 0, 0x50, 1, 2, 3, 4, 5]),
      b,
      2,
      11,
    );
    expect(b, [65, 66, 65, 66, 65, 66, 65, 66, 1, 2, 3, 4, 5]);
    for (final input in [
      [0, 0, 0],
      [0, 2, 0],
      [0xf0, 255],
      [0x60, 0, 0, 0, 0, 0, 0],
      [0, 1],
    ]) {
      expect(
        () => decodeLz4Block(Uint8List.fromList(input), b, 0, 4),
        throwsFormatException,
      );
    }
  });

  test('截断、变更魔数、字典、压缩格式、长度或结束标志均拒绝', () {
    final bytes = sampleBuildFile(compressed: true);
    for (var i = 0; i < bytes.length; i++) {
      expect(
        () => _append(Uint8List.sublistView(bytes, 0, i), 'x'),
        throwsA(_failure(DraftIssue.unsupported)),
      );
    }
    for (final i in [
      0,
      12,
      20,
      28,
      32,
      60,
      68,
      80,
      88,
      96,
      108,
      124,
      bytes.length - 1,
    ]) {
      final bad = Uint8List.fromList(bytes);
      bad[i] ^= 0xff;
      expect(
        () => _append(bad, 'x'),
        throwsA(_failure(DraftIssue.unsupported)),
        reason: 'offset $i',
      );
    }
    expect(
      () => draftIdentity(Uint8List.fromList([10, 255, 255])),
      throwsFormatException,
    );
  });

  test('限制游戏可用装备、英雄技能、UTF-8 名称字节数与组容量', () {
    expect(
      () => _build(name: '汉' * 17),
      throwsA(_failure(DraftIssue.invalidName)),
    );
    expect(
      () => _build(name: '<x>'),
      throwsA(_failure(DraftIssue.invalidName)),
    );
    expect(() => _build(items: []), throwsA(_failure(DraftIssue.empty)));
    expect(
      () => _build(items: [3]),
      throwsA(_failure(DraftIssue.unavailableItems)),
    );
    expect(
      () => _build(items: [999]),
      throwsA(_failure(DraftIssue.unavailableItems)),
    );
    expect(
      () => _build(items: List.filled(25, 1)),
      throwsA(_failure(DraftIssue.tooLarge)),
    );
    expect(
      () => _build(order: [(skill: 1, cost: 0)]),
      throwsA(_failure(DraftIssue.invalidSkills)),
    );
    expect(
      () => _build(order: [(skill: 3, cost: 3)]),
      throwsA(_failure(DraftIssue.invalidSkills)),
    );
    expect(_build(name: '汉' * 16).itemCount, 2);
  });

  test('同一次确认只能提交一次', () async {
    var commits = 0;
    final ready = PendingDraft(42, () async {
      commits++;
    });
    await ready.commit();
    await expectLater(ready.commit(), throwsA(_failure(DraftIssue.changed)));
    expect(commits, 1);
  });
}
