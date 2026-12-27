import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/src/app/appearance_controller.dart';
import 'package:luma/src/app/providers.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/appearance/local_appearance.dart';
import 'package:luma/storage.dart';

class _DelayedRepository implements AppearanceRepository {
  final firstWrite = Completer<void>();
  final writes = <Appearance>[];

  @override
  Future<Appearance> load() async => const Appearance();

  @override
  Future<void> save(Appearance value) async {
    writes.add(value);
    if (writes.length == 1) {
      await firstWrite.future;
      throw Exception('第一份设置保存失败');
    }
  }
}

void main() {
  test('安装语言只应用于首次启动，升级后继续使用用户选择的语言', () async {
    final db = LumaDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final preferences = DriftPreferences(db);
    var calls = 0;
    final repository = LocalAppearance(
      preferences,
      initialLanguage: () async {
        calls++;
        return AppLanguage.en;
      },
    );
    final first = await repository.load();
    expect(first.language, AppLanguage.en);
    expect(first.mode, AppearanceMode.dark);
    expect(first.tint, ThemeTint.blue);
    expect(
      (await LocalAppearance(preferences).load()).language,
      AppLanguage.en,
    );
    await repository.save(first.copyWith(language: AppLanguage.zh));
    expect((await repository.load()).language, AppLanguage.zh);
    expect(calls, 1);
  });

  test('SQLite 中的外观可重新读取，未知字段与损坏数据不会阻止启动', () async {
    final db = LumaDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final preferences = DriftPreferences(db);
    final repository = LocalAppearance(preferences);
    final initial = await repository.load();
    expect(initial.mode, AppearanceMode.dark);
    expect(initial.tint, ThemeTint.blue);
    expect(initial.themeColor(0xFF336611), 0xFF1684EF);
    await repository.save(
      const Appearance(mode: AppearanceMode.system, tint: ThemeTint.automatic),
    );
    expect((await repository.load()).mode, AppearanceMode.system);
    expect((await repository.load()).themeColor(0xFF336611), 0xFF336611);
    await repository.save(
      const Appearance(
        language: AppLanguage.en,
        accent: Accent.rose,
        mode: AppearanceMode.dark,
        compact: true,
        animate: false,
        sidebarExpanded: false,
        tint: ThemeTint.custom,
        customColor: 0xFF1299AD,
        minimizeOnClose: true,
      ),
    );
    final stored = await LocalAppearance(DriftPreferences(db)).load();
    expect(stored.language, AppLanguage.en);
    expect(stored.sidebarExpanded, isFalse);
    expect(stored.accent, Accent.rose);
    expect(stored.mode, AppearanceMode.dark);
    expect(stored.compact, isTrue);
    expect(stored.animate, isFalse);
    expect(stored.tint, ThemeTint.custom);
    expect(stored.customColor, 0xFF1299AD);
    expect(stored.themeColor(0xFF336611), 0xFF1299AD);
    expect(stored.minimizeOnClose, isTrue);
    await preferences.write(
      LocalAppearance.key,
      '{"accent": "unknown", "mode": "light", "language": "unknown", "extra": true}',
    );
    final recovered = await repository.load();
    expect(recovered.language, AppLanguage.zh);
    expect(recovered.sidebarExpanded, isNull);
    expect(recovered.accent, Accent.jade);
    expect(recovered.mode, AppearanceMode.light);
    expect(recovered.tint, ThemeTint.blue);
    expect(recovered.themeColor(0xFF336611), 0xFF1684EF);
    expect(recovered.minimizeOnClose, isTrue);
    await preferences.write(
      LocalAppearance.key,
      '{"minimizeOnClose":false,"minimizeTarget":"taskbar","paletteStyle":"soft"}',
    );
    final old = await repository.load();
    expect(old.minimizeOnClose, isFalse);
    await repository.save(old);
    final updated = await preferences.read(LocalAppearance.key);
    expect(updated, isNot(contains('minimizeTarget')));
    expect(updated, isNot(contains('paletteStyle')));
    await preferences.write(
      LocalAppearance.key,
      '{"tint":"custom","customColor":-1,"paletteStyle":"invalid","minimizeTarget":"gone","minimizeOnClose":"true","compact":true}',
    );
    final invalid = await repository.load();
    expect(invalid.tint, ThemeTint.blue);
    expect(invalid.customColor, isNull);
    expect(invalid.minimizeOnClose, isTrue);
    expect(invalid.compact, isTrue);
    for (final text in ['{broken', 'null', '42', '{"compact": "true"}']) {
      await preferences.write(LocalAppearance.key, text);
      expect((await repository.load()).compact, isFalse);
    }
  });

  test('连续修改先显示最后一次，旧的失败不会覆盖新状态或中断写入队列', () async {
    final repository = _DelayedRepository();
    final container = ProviderContainer.test(
      overrides: [appearanceRepositoryProvider.overrideWithValue(repository)],
    );
    await container.read(appearanceProvider.future);
    final controller = container.read(appearanceProvider.notifier);
    const first = Appearance(accent: Accent.blue);
    const last = Appearance(accent: Accent.violet);
    final pending = [controller.apply(first), controller.apply(last)];
    await Future<void>.delayed(Duration.zero);
    expect(repository.writes, [first]);
    expect(container.read(appearanceProvider).requireValue.value, same(last));
    repository.firstWrite.complete();
    await Future.wait(pending);
    expect(repository.writes, [first, last]);
    expect(container.read(appearanceProvider).requireValue.issue, isNull);
  });
}
