import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/atlas/updates.dart';

void main() {
  test('双端选择的 66 档连续映射到有效徽章，跨级跳过不存在的编号', () {
    expect(PlayerRank.count, 66);
    expect(PlayerRank.badgeAt(5), 16);
    expect(PlayerRank.badgeAt(6), 21);
    for (var i = 0; i < PlayerRank.count; i++) {
      expect(PlayerRank.indexOf(PlayerRank.badgeAt(i)), i);
    }
    expect(() => PlayerRank.badgeAt(-1), throwsRangeError);
    expect(() => PlayerRank.badgeAt(66), throwsRangeError);
    expect(() => PlayerRank.indexOf(17), throwsArgumentError);
  });
  final today = DateTime.utc(2026, 12, 27);
  GameUpdate note(DateTime at, {bool translation = false}) => GameUpdate(
    source: translation ? UpdateSource.bilibili : UpdateSource.steam,
    title: 'update',
    published: at,
    text: '',
    link: Uri.parse(
      'https://store.steampowered.com/news/app/1422450/view/12345',
    ),
  );

  test('公告去重和倒序，跳过未来与翻译，边界向内取整且没有重叠', () {
    final updates = [
      note(DateTime.utc(2026, 12, 23, 21, 54, 34)),
      note(DateTime.utc(2026, 12, 24), translation: true),
      note(DateTime.utc(2026, 12, 25, 19, 49)),
      note(DateTime.utc(2026, 12, 25, 19, 49)),
      note(DateTime.utc(2026, 12, 29)),
    ];
    final periods = PatchPeriod.from(updates, now: today);
    expect(periods, hasLength(2));
    expect(periods.first.current, isTrue);
    expect(periods.first.start, DateTime.utc(2026, 12, 25, 20));
    expect(periods.first.end, isNull);
    expect(periods.last.start, DateTime.utc(2026, 12, 23, 22));
    expect(periods.last.end, DateTime.utc(2026, 12, 25, 19));
    expect(periods.first.started(DateTime.utc(2026, 12, 25, 19, 55)), isFalse);
  });

  test('补丁间距不足一小时不合并相邻版本，缺失官方日期时不取全部样本', () {
    final list = PatchPeriod.from([
      note(DateTime.utc(2026, 12, 26, 12, 4)),
      note(DateTime.utc(2026, 12, 26, 12, 23)),
      note(DateTime.utc(2026, 12, 26, 12, 56)),
      note(DateTime.utc(2026, 12, 25)),
    ], now: today);
    expect(list, hasLength(2));
    expect(list.last.end, DateTime.utc(2026, 12, 26, 12));
    expect(PatchPeriod.from([], now: today), isEmpty);
  });

  test('单个大段、自选小段和高分段均按有效徽章编码限制上下界', () {
    expect(const RankSpan.all().low, isNull);
    expect(RankSpan.tier(11).high, 116);
    expect(RankSpan.tier(9).label, '幽虚影');
    expect(RankSpan(92, 92).label, '幽虚影 II');
    expect(RankSpan(91, 116).label, '幽虚影及以上');
    expect(RankSpan(86, 93).label, '神谕者 VI – 幽虚影 III');
    expect(() => RankSpan(86, 90), throwsArgumentError);
    expect(() => RankSpan(96, 91), throwsArgumentError);
  });
}
