import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luma/src/app/providers.dart';
import 'package:luma/src/appearance/appearance.dart';

enum AppearanceIssue { read, write }

typedef AppearanceState = ({Appearance value, AppearanceIssue? issue});

final appearanceProvider =
    AsyncNotifierProvider<AppearanceController, AppearanceState>(
      AppearanceController.new,
    );

/// 乐观应用外观。串行保存使快速切换时最后一次选择最终生效。
class AppearanceController extends AsyncNotifier<AppearanceState> {
  Future<void> _pending = Future.value();
  int _revision = 0;
  Future<void> get pending => _pending;

  @override
  Future<AppearanceState> build() async {
    final repository = ref.watch(appearanceRepositoryProvider);
    try {
      return (value: await repository.load(), issue: null);
    } on Exception {
      return (value: const Appearance(), issue: AppearanceIssue.read);
    }
  }

  Future<void> apply(Appearance next) {
    final repository = ref.read(appearanceRepositoryProvider);
    final revision = ++_revision;
    state = AsyncData((value: next, issue: null));
    return _pending = _pending.then((_) async {
      try {
        await repository.save(next);
      } on Exception {
        if (ref.mounted && revision == _revision) {
          state = AsyncData((value: next, issue: AppearanceIssue.write));
        }
      }
    });
  }
}
