import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/atlas_host.dart';

void main() {
  testWidgets('只展示作者社区分组，名字按回车查询，跨英雄 ID 搜索与剪贴板可用', (tester) async {
    final feeds = SampleFeeds();
    final desk = await openAtlas(tester, sample: feeds);
    feeds.requests.clear();
    desk.showBuilds(2);
    await tester.pumpAndSettle();
    expect(find.textContaining('胜率'), findsNothing);
    expect(find.text('实战推荐'), findsNothing);
    expect(find.text('热门出装'), findsOneWidget);
    expect(find.byKey(const Key('sample-days')), findsNothing);
    expect(find.text('本周收藏'), findsNothing);
    expect(find.text('3,500 场'), findsOneWidget);
    expect(find.text('53.3%'), findsOneWidget);
    expect(find.text('神谕者 II'), findsOneWidget);
    expect(find.byKey(const Key('guide-author-77')), findsOneWidget);
    expect(find.text('测试方案'), findsOneWidget);
    expect(feeds.paths.where((url) => url.contains('analytics/')), [
      '/v1/analytics/hero-build-stats',
    ]);
    expect(
      feeds.paths.where((path) => path.endsWith('/graphql')),
      hasLength(1),
    );
    await tester.tap(find.byKey(const Key('guide-author-77')));
    await tester.pumpAndSettle();
    expect(find.text('玩家战绩'), findsOneWidget);
    expect(feeds.paths, contains('/v1/players/77/match-history'));
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    expect(find.text('测试方案'), findsOneWidget);
    final field = find.byKey(const Key('guide-search'));
    final count = feeds.requests.length;
    await tester.enterText(field, '测试');
    await tester.pumpAndSettle();
    expect(feeds.requests, hasLength(count));
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(
      feeds.requests
          .where((r) => r.path.endsWith('/builds'))
          .last
          .queryParameters['search_name'],
      '测试',
    );
    await tester.enterText(field, '#2772');
    await tester.tap(find.byTooltip('搜索出装'));
    await tester.pumpAndSettle();
    final found = feeds.requests
        .where((r) => r.path.endsWith('/builds'))
        .last
        .queryParameters;
    expect(found['build_id'], '2772');
    expect(found.containsKey('hero_id'), isFalse);
    expect(find.textContaining('炽焱  ·'), findsOneWidget);

    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final copy = find.byKey(const ValueKey('copy-guide-2772'));
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(copied, '2772');
    expect(find.text('测试方案'), findsOneWidget);
    await tester.tap(find.text('测试方案'));
    await tester.pumpAndSettle();
    expect(find.text('保存到本机'), findsOneWidget);
    copied = null;
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(copied, '2772');
    expect(
      feeds.paths.where((url) => url.endsWith('/hero-build-stats')),
      hasLength(1),
    );
    expect(tester.takeException(), isNull);
  });
}
