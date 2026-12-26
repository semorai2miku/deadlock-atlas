import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/app/appearance_controller.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/gallery/gallery.dart';
import 'package:luma/src/gallery/palette.dart';
import 'package:material_ui/material_ui.dart';

/// 应用只在这里连接全局状态与组件画廊，组件本身只接收值和回调。
class LumaApp extends ConsumerWidget {
  const LumaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appearanceProvider);
    final data = state.value;
    final appearance = data?.value ?? const Appearance();
    final density = appearance.compact
        ? LumaDensity.compact
        : LumaDensity.comfortable;

    ThemeData theme(Brightness brightness) => LumaTheme.build(
      seed: appearance.seed,
      brightness: brightness,
      density: density,
    );

    final animate =
        appearance.animate && !MediaQuery.disableAnimationsOf(context);
    return MaterialApp(
      title: 'Luma UI',
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      themeMode: appearance.themeMode,
      themeAnimationDuration: animate ? LumaTheme.transition : Duration.zero,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: !animate),
        child: child!,
      ),
      home: data != null
          ? Gallery(
              value: appearance,
              storageFailed: data.storageFailed,
              onChange: (next) =>
                  unawaited(ref.read(appearanceProvider.notifier).apply(next)),
            )
          : Scaffold(
              body: Center(
                child: state.hasError
                    ? LumaStatus.failure(
                        retry: () => ref.invalidate(appearanceProvider),
                        title: '无法加载外观',
                      )
                    : const LumaStatus.loading(),
              ),
            ),
    );
  }
}
