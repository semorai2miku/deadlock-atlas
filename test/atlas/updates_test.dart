import 'package:flutter_test/flutter_test.dart';
import 'package:luma/foundation.dart';
import 'package:luma/network.dart';
import 'package:luma/src/atlas/update_text.dart';
import 'package:luma/src/atlas/updates.dart';
import 'package:luma/src/deadlock/update_feed.dart';
import 'package:luma/src/deadlock/updates_codec.dart';

import '../support/sample_feeds.dart';

void main() {
  Map<String, dynamic> event(
    String id, {
    int language = 6,
    String body = '中文公告',
  }) => {
    'appid': 1422450,
    'gid': id,
    'announcement_body': {
      'event_gid': id,
      'clanid': '45164767',
      'headline': language == 6 ? '公告' : 'Patch',
      'body': body,
      'posttime': 1797742073,
      'language': language,
      'hidden': 0,
      'banned': 0,
    },
  };

  test('同日公告按事件编号配对；官方未翻译时保留英文，中文补齐后仅出现一次', () {
    final rows = updatesFrom(
      compactSteamNews({
        'events': [event('111', language: 0, body: 'Original'), event('112')],
      }),
    );
    final pending = Journal(rows);
    expect(pending.official, hasLength(2));
    expect(pending.chineseCount, 1);
    expect(pending.translation(rows.firstWhere((e) => !e.chinese)), isNull);
    final complete = pending.merge(
      updatesFrom(
        compactSteamNews({
          'events': [event('111', body: '补齐中文')],
        }),
      ),
    );
    expect(complete.official, hasLength(2));
    final original = complete.official.firstWhere((e) => !e.chinese);
    expect(complete.translation(original)?.text, '补齐中文');
    expect(original.text, 'Original');
  });

  test('只接收目标游戏可公开阅读的官方公告，忽略其他应用、隐藏和编号不符的内容', () {
    final items = [
      event('1')..['appid'] = 570,
      event('2')..['gid'] = '3',
      event('../4'),
      event('../view/4'),
      event('9/../4'),
      event('5', language: 7),
      for (final key in ['banned', 'hidden', 'clanid'])
        event('9')..['announcement_body'][key] = 1,
    ];
    expect(() => compactSteamNews({'events': items}), throwsFormatException);
    final valid = compactSteamNews({
      'events': [...items, event('99')],
    });
    expect(valid, hasLength(1));
    expect(
      valid.single['link'],
      'https://store.steampowered.com/news/app/1422450/view/99?l=schinese',
    );
    expect(
      GameUpdate.allowed(
        Uri.parse('${valid.single['link']}&redirect=elsewhere'),
      ),
      isFalse,
    );
    expect(
      GameUpdate.allowed(Uri.parse('https://www.bilibili.com/read/cv8888')),
      isFalse,
    );
  });

  test('简体中文接口返回英文原文时不能误标译文；移除媒体、标记和外链', () {
    final input = event(
      '10',
      body: '[img src="https://example.invalid/"/][p][u]英雄调整：[/u][/p][list][*]炽焱：伤害 +2%[*][url=test]说明[/url][/list]',
    );
    final data = updatesFrom(
      compactSteamNews({
        'events': [input],
      }),
    ).single;
    expect(data.text, contains('英雄调整：'));
    expect(data.text, contains('• 炽焱：伤害 +2%'));
    expect(data.text, isNot(contains('https://')));
    expect(data.text, isNot(contains('[url')));
    expect(NoteLine.parse(data.text).first.style, NoteStyle.heading);
    final english = event('11', body: 'No translation');
    english['announcement_body']['headline'] = '仅翻译标题';
    expect(
      updatesFrom(
        compactSteamNews({
          'events': [english],
        }),
      ).single.chinese,
      isFalse,
    );
  });

  test('本地排版区分改动、标签和小标题，数值、负号与时间保留原样', () {
    final lines = NoteLine.parse(
      '更新时间：2026年12月23日 23:00（北京时间）\n\n【英雄调整】\n'
      '• 织焰：技能冷却 -2.5 秒\n'
      '• 15:30 前恢复开放\n-15% → -10%\n'
      '街头乱斗\n- 商店范围扩大',
    );
    expect(lines, hasLength(7));
    expect(lines.first.label, '更新时间');
    expect(lines.first.text, contains('23:00'));
    expect(lines[1].style, NoteStyle.heading);
    expect(lines[2].style, NoteStyle.bullet);
    expect(lines[2].label, '织焰');
    expect(lines[2].text, '技能冷却 -2.5 秒');
    expect(lines[3].label, isNull);
    expect(lines[3].text, '15:30 前恢复开放');
    expect(lines[4].text, '-15% → -10%');
    expect(lines[5].style, NoteStyle.heading);
    expect(lines[6].text, '商店范围扩大');
  });

  test('公告客户端仅放行固定的 Steam 简中查询，不再连接旧专栏', () async {
    final json = SampleFeeds();
    final client = ThumbnailClient(json);
    addTearDown(client.close);
    for (final recent in [false, true]) {
      await client.fetch(UpdateFeed.index(true, recent: recent));
    }
    expect(json.requests.map((r) => r.queryParameters['count']), ['50', '10']);
    for (final uri in [
      Uri.https('api.bilibili.com', '/x/article/list/web/articles', {
        'id': '881299',
      }),
      Uri.https(
        'store.steampowered.com',
        '/events/ajaxgetpartnereventspageable/',
        {'appid': '570'},
      ),
    ]) {
      await expectLater(
        client.fetch(PublicResource(uri)),
        throwsA(isA<ResourceFailure>()),
      );
    }
    expect(json.requests, hasLength(2));
  });
}
