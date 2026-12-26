import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/app/luma_app.dart';
import 'package:luma/src/app/providers.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:material_ui/material_ui.dart';

final class TestAppearanceRepository implements AppearanceRepository {
  TestAppearanceRepository({this.value = const Appearance()});

  Appearance value;
  bool fails = false;
  int saves = 0;

  @override
  Future<Appearance> load() async {
    if (fails) throw Exception('模拟读取失败');
    return value;
  }

  @override
  Future<void> save(Appearance next) async {
    if (fails) throw Exception('模拟写入失败');
    saves++;
    value = next;
  }
}

Future<TestAppearanceRepository> openGallery(
  WidgetTester tester, {
  Size size = const Size(1180, 800),
  TestAppearanceRepository? repository,
  Key? previewKey,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final store = repository ?? TestAppearanceRepository();
  await tester.pumpWidget(
    RepaintBoundary(
      key: previewKey,
      child: ProviderScope(
        overrides: [appearanceRepositoryProvider.overrideWithValue(store)],
        child: const LumaApp(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return store;
}
