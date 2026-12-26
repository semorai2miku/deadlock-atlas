import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/dashboard.dart';
import 'package:luma/src/atlas/library.dart';

import '../support/sample_feeds.dart';

void main() {
  test('旧资料保留默认布局，手动清空布局和无法识别的资料分开处理', () async {
    final db = MemoryPreferences();
    db.values[LocalLibrary.key] = '{"recent":[77],"linkedAccount":42}';
    final local = LocalLibrary(db);
    final legacy = await local.load();
    expect(legacy.dashboard.blocks, const Dashboard.defaults().blocks);
    await local.save(legacy.arrange(Dashboard([], [])));
    expect((await local.load()).dashboard.blocks, isEmpty);
    expect(
      Dashboard.fromJson({
        'blocks': ['unknown'],
      }).blocks,
      const Dashboard.defaults().blocks,
    );
    expect(
      Dashboard.fromJson({
        'blocks': ['leaders', 'leaders', 'unknown'],
      }).blocks,
      [HomeBlock.leaders],
    );
  });
  test('布局按序排成双列，换号、保存出装和最近查询互不覆盖', () async {
    const entries = [
      HomeBlock.saved,
      HomeBlock.recent,
      HomeBlock.profile,
      HomeBlock.updates,
      HomeBlock.leaders,
    ];
    final local = LocalLibrary(MemoryPreferences());
    final layout = Dashboard(entries, [HomeBlock.profile]);
    final library = const Library()
        .arrange(layout)
        .link(42)
        .remember(1)
        .remember(2)
        .forget(1)
        .put(const SavedGuide(2, 41, '出装', '', []));
    await local.save(library);
    final restored = await local.load();
    expect(restored.dashboard.rows(twoColumns: true), [
      entries.take(2).toList(),
      [HomeBlock.profile],
      entries.skip(3).toList(),
    ]);
    expect(restored.dashboard.rows(twoColumns: false), hasLength(5));
    expect(restored.linkedAccount, 42);
    expect(restored.recent, [2]);
    expect(restored.guides.single.id, 41);
  });
}
