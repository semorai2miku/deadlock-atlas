import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luma/src/app/providers.dart';
import 'package:luma/src/appearance/appearance.dart';

typedef AppearanceState = ({Appearance value, bool storageFailed});

final appearanceProvider =
    AsyncNotifierProvider<AppearanceController, AppearanceState>(
      AppearanceController.new,
    );

/// 乐观应用外观。串行保存使快速切换时最后一次选择最终生效。
class AppearanceController extends AsyncNotifier<AppearanceState> {
  Future<void> _pending = Future.value();

  @override
  Future<AppearanceState> build() async {
    final repository = ref.watch(appearanceRepositoryProvider);
    try {
      return (value: await repository.load(), storageFailed: false);
    } on Exception {
      return (value: const Appearance(), storageFailed: true);
    }
  }

  Future<void> apply(Appearance next) {
    final repository = ref.read(appearanceRepositoryProvider);
    state = AsyncData((value: next, storageFailed: false));
    return _pending = _pending.then((_) async {
      try {
        await repository.save(next);
      } on Exception {
        if (ref.mounted && identical(state.value?.value, next)) {
          state = AsyncData((value: next, storageFailed: true));
        }
      }
    });
  }
}
