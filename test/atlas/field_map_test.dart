import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/atlas/field_clock.dart';
import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/atlas_storage/wiki_archive.dart';
import 'package:luma/src/atlas_storage/wiki_edition.dart';
import 'package:luma/src/l10n/language.dart';

void main() {
  final book = WikiArchive.open('assets/wiki/atlas.sqlite')!;
  tearDownAll(book.close);
  final raw = book.catalog('assets/map')!.body;
  final map = FieldMap.parse(jsonDecode(raw));
  FieldSite one(SiteKind kind) => map.sites.firstWhere((s) => s.kind == kind);

  test('地图在中英文共用，三路和建筑坐标方向与世界坐标一致', () {
    expect(book.localized(AppLanguage.en).catalog('assets/map')!.body, raw);
    expect(map.lanes[Lane.yellow]!.any((p) => p.x < -6000), isTrue);
    expect(map.lanes[Lane.green]!.any((p) => p.x > 6000), isTrue);
    expect(map.sites.where((s) => s.objective != null), hasLength(16));
    for (final site in map.sites.where((s) => s.objective != null)) {
      expect(site.position.y.sign, site.objective!.team == 0 ? -1 : 1);
    }
    expect(one(SiteKind.portal).exit, isNotNull);
    expect(one(SiteKind.boss).position, (x: 0.0, y: 0.0));
    expect(map.sites.map((s) => s.kind).toSet(), SiteKind.values.toSet());
  });

  test('无效点位、零刷新周期与缺失图层无法覆盖已有资料', () {
    final doc =
        jsonDecode(File('wiki/atlas.json').readAsStringSync()) as WikiFields;
    final catalog = doc['catalog'] as WikiFields;
    final data = catalog.remove('map') as WikiFields;
    expect(() => WikiEdition.parse(jsonEncode(doc)), throwsFormatException);
    catalog['map'] = data;
    final timers = data['timers'] as WikiFields;
    timers['boss'] = [0, 0];
    expect(() => WikiEdition.parse(jsonEncode(doc)), throwsFormatException);
    timers['boss'] = [0, 420];
    (data['sites'] as WikiFields)['weak'] = [
      [99999, 0, 0],
    ];
    expect(() => WikiEdition.parse(jsonEncode(doc)), throwsFormatException);
  });

  test('每个营地独立计时，回退改写一处记录不会重置其余点位', () {
    final clock = FieldClock(map);
    final weak = one(SiteKind.weak);
    final strong = one(SiteKind.strong);
    expect(clock.clear(weak, 119), isFalse);
    expect(clock.clear(weak, 120), isTrue);
    expect(clock.read(weak, 204).next, 205);
    expect(clock.clear(weak, 204), isFalse);
    expect(clock.clear(weak, 205), isTrue);
    expect(clock.clear(weak, 670), isTrue);
    expect(clock.clear(strong, 670), isTrue);
    expect(clock.clear(weak, 300), isTrue);
    expect(clock.read(weak, 670).phase, SitePhase.available);
    expect(clock.read(strong, 670).next, 990);
    clock.undo(weak);
    expect(clock.read(weak, 300).phase, SitePhase.available);
    expect(clock.read(weak, 209).phase, SitePhase.waiting);
    clock.reset();
    expect(clock.modified, isFalse);
  });

  test('区分固定刷新、灵魂罐候选侧和随机裂隙，不虚构采集结果', () {
    final clock = FieldClock(map);
    final bridge = one(SiteKind.bridge);
    expect(clock.read(bridge, 299).next, 300);
    expect(clock.read(bridge, 300).next, 600);
    expect(clock.clear(bridge, 300), isFalse);
    final west = map.sites.firstWhere(
      (e) => e.kind == SiteKind.urn && e.position.x < 0,
    );
    expect(clock.read(west, 599).phase, SitePhase.waiting);
    expect(clock.read(west, 600).phase, SitePhase.possible);
    expect(clock.read(west, 900).phase, SitePhase.waiting);
    final rift = one(SiteKind.rift);
    expect(clock.read(rift, 400).next, 600);
    expect(clock.read(rift, 1200).next, isNull);
    expect(clock.clear(rift, 1200), isFalse);
  });
}
