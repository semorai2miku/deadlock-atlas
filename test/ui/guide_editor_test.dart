import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/app/steam_draft.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/private_build.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';

class _Drafts implements DraftGateway {
  final prepared = <PrivateBuild>[];
  final written = <PrivateBuild>[];
  DraftIssue? reject;

  @override
  Future<PendingDraft> prepare(PrivateBuild build) async {
    prepared.add(build);
    return PendingDraft(99, () async {
      if (reject case final issue?) throw DraftFailure(issue);
      written.add(build);
    });
  }
}

Finder _key(String value) => find.byKey(Key(value));
Future<void> _tap(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty && _key('guide-scroll').evaluate().isNotEmpty) {
    await tester.scrollUntilVisible(
      target,
      280,
      scrollable: find
          .descendant(
            of: _key('guide-scroll'),
            matching: find.byType(Scrollable),
          )
          .first,
    );
  }
  if (target.hitTestable().evaluate().isEmpty) {
    await Scrollable.ensureVisible(tester.element(target), alignment: .5);
  }
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    '移动端可复制 ID、收藏和编辑，不出现游戏写入入口',
    (tester) async {
      expect(SteamDraftGateway.current, isNull);
      final desk = await openAtlas(
        tester,
        drafts: SteamDraftGateway.current,
        size: const Size(420, 800),
      );
      desk.showBuilds(1);
      await tester.pumpAndSettle();
      expect(_key('copy-guide-2772'), findsOneWidget);
      await _tap(tester, find.text('测试方案'));
      await _tap(tester, find.text('保存'));
      await _tap(tester, find.text('编辑我的副本'));
      expect(_key('add-items-0'), findsOneWidget);
      expect(_key('export-guide'), findsNothing);
      expect(find.textContaining('写入游戏'), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant(<TargetPlatform>{
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets('新建出装、跨筛选添加装备、编辑分组和加点，保存可重新打开', (tester) async {
    final prefs = MemoryPreferences();
    final desk = await openAtlas(tester, preferences: prefs);
    desk.showBuilds(1);
    await tester.pumpAndSettle();
    await _tap(tester, _key('new-guide'));
    await tester.enterText(_key('new-guide-name'), '测试私人方案');
    await _tap(tester, find.text('创建'));
    expect(find.text('测试私人方案'), findsOneWidget);
    expect(_key('export-guide'), findsNothing);
    expect(find.byTooltip('删除本地副本'), findsNothing);
    expect(desk.library.guides, isEmpty);
    expect(find.textContaining('ID '), findsNothing);
    await _tap(tester, _key('group-menu-0'));
    await _tap(tester, find.text('编辑分组'));
    await tester.enterText(_key('group-name'), '对线');
    await tester.enterText(_key('group-note'), '灵活调整');
    await _tap(tester, find.text('应用'));
    await _tap(tester, _key('add-items-0'));
    await _tap(tester, _key('pick-item-3'));
    await tester.enterText(_key('add-item-search'), '扩容');
    await tester.pumpAndSettle();
    expect(_key('pick-item-3'), findsNothing);
    await _tap(tester, _key('pick-item-2'));
    await _tap(tester, _key('apply-items'));
    await _tap(tester, find.byTooltip('移除装备').first);
    await _tap(tester, _key('add-items-0'));
    expect(_key('pick-item-2'), findsNothing);
    await _tap(tester, _key('pick-item-3'));
    await _tap(tester, _key('apply-items'));
    await _tap(tester, _key('add-group'));
    await tester.enterText(_key('group-name'), '临时');
    await _tap(tester, find.text('应用'));
    await _tap(tester, _key('group-menu-4'));
    await _tap(tester, find.text('删除分组'));
    await _tap(tester, _key('skill-step-1'));
    await _tap(tester, _key('skill-step-1'));
    await _tap(tester, _key('skill-step-1'));
    await _tap(tester, find.byTooltip('上一步'));
    await _tap(tester, find.text('保存修改'));
    final saved = (await LocalLibrary(prefs).load()).guides.single;
    expect(saved.id, isNegative);
    expect(saved.hero, 1);
    expect(saved.name, '测试私人方案');
    expect(saved.sections, hasLength(4));
    expect(saved.sections.first.name, '对线');
    expect(saved.sections.first.note, '灵活调整');
    expect(saved.sections.first.items, [2, 3]);
    expect(saved.sections.last.optional, isTrue);
    expect(saved.steps, [(skill: 1, cost: 0), (skill: 1, cost: 1)]);
    expect(saved.unlocks, [1]);
    expect(saved.levels, [1]);
    await _tap(tester, find.byTooltip('返回'));
    await _tap(tester, _key('saved-guides'));
    await _tap(tester, find.text('测试私人方案'));
    expect(find.text('对线'), findsOneWidget);
    expect(find.text('灵活调整'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('写入前校验、展示当前 Steam 账号并确认，取消和账号变化不改存档', (tester) async {
    final gateway = _Drafts();
    final desk = await openAtlas(
      tester,
      drafts: gateway,
      size: const Size(460, 750),
    );
    desk.showBuilds(1);
    await tester.pumpAndSettle();
    await _tap(tester, _key('new-guide'));
    await _tap(tester, find.text('创建'));
    await tester.enterText(_key('guide-note'), '本机备注');
    await _tap(tester, _key('export-guide'));
    expect(find.text('请至少添加一件商店装备'), findsOneWidget);
    expect(gateway.prepared, isEmpty);
    await _tap(tester, _key('add-items-0'));
    await _tap(tester, _key('pick-item-2'));
    await _tap(tester, _key('apply-items'));
    await _tap(tester, _key('export-guide'));
    expect(gateway.prepared.single.itemCount, 1);
    expect(gateway.written, isEmpty);
    expect(find.text('Steam 好友代码  99\n炽焱 · 自定义出装'), findsOneWidget);
    expect(find.textContaining('仅新增'), findsNothing);
    await _tap(tester, find.text('取消'));
    expect(gateway.written, isEmpty);
    final confirm = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('写入游戏'),
    );
    gateway.reject = DraftIssue.accountChanged;
    await _tap(tester, _key('export-guide'));
    await _tap(tester, confirm);
    expect(gateway.written, isEmpty);
    expect(find.text('Steam 账号已切换，请重新确认'), findsOneWidget);
    gateway.reject = null;
    await _tap(tester, _key('export-guide'));
    await _tap(tester, confirm);
    expect(gateway.written.single.groups.single.items, [2]);
    expect(gateway.written.single.name, '炽焱 · 自定义出装');
    expect(find.textContaining('已写入游戏'), findsOneWidget);
    await _tap(tester, find.byTooltip('返回'));
    expect(find.text('出装还有未保存的修改。'), findsOneWidget);
    await _tap(tester, find.text('取消'));
    await _tap(tester, find.text('保存修改'));
    expect(desk.library.guides.single.note, '本机备注');
    expect(tester.takeException(), isNull);
  });
}
