// 只在独立的 Windows Profile 入口运行。使用内存库和模拟账号，不写用户资料。
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luma/foundation.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/app/appearance_controller.dart';
import 'package:luma/src/app/atlas_app.dart';
import 'package:luma/src/app/providers.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/appearance/local_appearance.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/update_feed.dart';
import 'package:luma/src/desk/battle_filters.dart';
import 'package:luma/src/desk/journal_controller.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

import '../test/support/sample_feeds.dart';
import 'windows/hidden_probe.dart';

final _frames = <FrameTiming>[];
final _measurements = <String, Object>{};
final _errors = <String>[];
final _report = File('build/windows-frame-times.json');
Future<void> _wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

void _write() {
  _report.writeAsStringSync(
    const JsonEncoder.withIndent('  ')
        .convert({..._measurements, 'errors': _errors}),
  );
}

Future<void> _sample(String name, Future<void> Function() action) async {
  // Flutter 引擎会分批返回帧时序，在每段操作后留出一次批次的时间。
  _frames.clear();
  await action();
  await _wait(1250);
  final frames = List<FrameTiming>.of(_frames);
  if (frames.isEmpty) throw StateError('No frame timings received: $name');
  Map<String, Object> summary(int Function(FrameTiming) value) {
    final list = frames.map(value).toList()..sort();
    double ms(int us) => double.parse((us / 1000).toStringAsFixed(2));
    return {
      'medianMs': ms(list[list.length ~/ 2]),
      'p95Ms': ms(list[(list.length * .95).ceil() - 1]),
      'maxMs': ms(list.last),
      'over16ms': list.where((v) => v > 16667).length,
    };
  }

  _measurements[name] = {
    'frames': frames.length,
    'build': summary((f) => f.buildDuration.inMicroseconds),
    'raster': summary((f) => f.rasterDuration.inMicroseconds),
  };
  _write();
}

Element _element(bool Function(Widget) match, {Element? root}) {
  Element? found;
  void visit(Element element) {
    if (found != null) return;
    if (match(element.widget)) {
      found = element;
      return;
    }
    element.visitChildren(visit);
  }

  visit(root ?? WidgetsBinding.instance.rootElement!);
  return found ?? (throw StateError('Missing control in test app'));
}

T _widget<T extends Widget>([Key? key]) =>
    _element((widget) => widget is T && (key == null || widget.key == key))
            .widget
        as T;

String _clientSize() {
  final scaffold = _element((w) => w is Scaffold);
  final view = View.of(scaffold);
  final physical = scaffold.size! * view.devicePixelRatio;
  return '${physical.width.round()}x${physical.height.round()}';
}

Future<void> _initial(String mode) async {
  final binding = WidgetsBinding.instance;
  keepProbeHidden();
  final viewport = _element((w) => w is Scaffold);
  final dpr = View.of(viewport).devicePixelRatio;
  final sizes = <String>[_clientSize()];
  final firstFrames = <int>[];
  late final List<Map<String, dynamic>> steps;
  var recording = true;
  binding.addPersistentFrameCallback((_) {
    if (!recording || !viewport.mounted) return;
    final size = viewport.size! * dpr;
    final pixels = '${size.width.round()}x${size.height.round()}';
    if (sizes.last != pixels) {
      sizes.add(pixels);
      firstFrames.add(binding.platformDispatcher.frameData.frameNumber);
    }
  });
  await _sample('firstFrames', () async {
    final result = await Process.run('powershell.exe', [
      '-NoProfile',
      '-NonInteractive',
      '-File',
      'tool/windows/resize_sample.ps1',
      '-RunnerId',
      '$pid',
      '-First',
      if (mode.contains('drag')) '-DragFirst',
      if (mode == 'busy') '-Busy',
      if (mode == 'minimize') '-Minimize',
      if (mode.endsWith('direct')) '-Direct',
      if (mode.startsWith('idle')) '-Idle',
      if (mode.endsWith('key')) '-Keyboard',
    ]);
    recording = false;
    if (result.exitCode != 0) throw StateError(result.stderr.toString());
    steps = (jsonDecode(result.stdout.toString()) as List)
        .cast<Map<String, dynamic>>();
    _measurements['initial'] = steps;
    _measurements['visible'] = sizes;
    final expected = [sizes.first];
    for (final action in steps) {
      final client = action['client'] as String;
      if (expected.last != client) expected.add(client);
    }
    if (sizes.join(',') != expected.join(',')) {
      throw StateError('Flutter viewport $sizes differs from native $expected');
    }
    if (_clientSize() != sizes.first) {
      throw StateError('Initial client size not restored');
    }
  });
  // FrameTiming 和原生计时器使用同一 UTC 时间基准。按帧号匹配实际
  // 绘制出目标尺寸的第一帧，避免把消息返回误当成绘制完成。
  final frames = {for (final timing in _frames) timing.frameNumber: timing};
  final startUs = steps.first['unixUs'] as int;
  _measurements['frameTrace'] = [
    for (final frame in _frames)
      {
        'atMs':
            (frame.timestampInMicroseconds(FramePhase.rasterFinishWallTime) -
                startUs) ~/
            1000,
        'rasterMs': frame.rasterDuration.inMilliseconds,
        'newSize': firstFrames.contains(frame.frameNumber),
      },
  ];
  var i = 0;
  for (final step in steps) {
    final start = step.remove('unixUs') as int;
    step['atMs'] = (start - startUs) ~/ 1000;
    if (sizes[i] == step['client']) continue;
    final frame = frames[firstFrames[i++]];
    if (frame == null) throw StateError('Missing frame timing for $step');
    final end = frame.timestampInMicroseconds(FramePhase.rasterFinishWallTime);
    final elapsed = end - start;
    if (elapsed < 0) throw StateError('Invalid wall clock interval $elapsed');
    step['frameMs'] = double.parse((elapsed / 1000).toStringAsFixed(2));
    step['buildUs'] = frame.buildDuration.inMicroseconds;
    step['rasterUs'] = frame.rasterDuration.inMicroseconds;
  }
  _write();
}

Future<void> _measureDrags(String size) async {
  for (final grow in [false, true]) {
    final name = grow ? 'grow' : 'resize';
    await _sample(name, () async {
      final result = await Process.run('powershell.exe', [
        '-NoProfile',
        '-NonInteractive',
        '-File',
        'tool/windows/resize_sample.ps1',
        '-RunnerId',
        '$pid',
        if (grow) '-Grow',
      ]);
      if (result.exitCode != 0) throw StateError(result.stderr.toString());
      final data = jsonDecode(result.stdout.toString()) as Map<String, dynamic>;
      final times = (data['times'] as List).cast<num>();
      final gaps = [
        for (int i = 1; i < times.length; i++) times[i] - times[i - 1],
      ]..sort();
      _measurements['${name}Window'] = {
        'surfaceChanges': data['changes'] as int,
        'steps': times.length,
        'elapsedMs': times.last.round(),
        'p95GapMs': gaps[(gaps.length * .95).ceil() - 1],
        'maxGapMs': gaps.last,
      };
    });
    await _wait(160);
    if (size != _clientSize()) {
      throw StateError('Viewport not restored');
    }
  }
}

/// 在独立测试窗口内分发手势，覆盖每秒多次换向，不移动系统鼠标。
Future<void> _rankDrag(AtlasState state) async {
  state.select(Section.stats);
  await _wait(850);
  _widget<OutlinedButton>(const Key('meta-rank')).onPressed!();
  await _wait(1450);
  final slider = _element((w) => w is RangeSlider);
  final box = slider.findRenderObject()! as RenderBox;
  final origin = box.localToGlobal(Offset(24, box.size.height / 2));
  final distance = box.size.width - 48;
  final binding = WidgetsBinding.instance;
  var highest = 0.0;
  final initial = _widget<ChoiceChip>(const ValueKey('rank-tier-5'));
  var previous = origin;
  await _sample('rankDrag', () async {
    binding.handlePointerEvent(PointerDownEvent(pointer: 17, position: origin));
    for (var i = 0; i < 240; i++) {
      final part = 1 - ((i % 60) - 30).abs() / 30;
      final point = origin + Offset(distance * .91 * part, 0);
      binding.handlePointerEvent(
        PointerMoveEvent(pointer: 17, position: point, delta: point - previous),
      );
      previous = point;
      await _wait(8);
      final value = (slider.widget as RangeSlider).values.start;
      if (value > highest) highest = value;
    }
    binding.handlePointerEvent(PointerUpEvent(pointer: 17, position: previous));
  });
  final end = (slider.widget as RangeSlider).values.start;
  if (highest < 45 || end > 5) throw StateError('Drag failed: $highest / $end');
  _measurements['highest'] = highest;
  _measurements['end'] = end;
  _measurements['sameShortcut'] = identical(
    initial,
    _widget<ChoiceChip>(const ValueKey('rank-tier-5')),
  );
}

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  binding.addTimingsCallback(_frames.addAll);
  FlutterError.onError = (error) {
    if (_errors.length < 3) _errors.add(error.exceptionAsString());
  };
  final timer = Timer(const Duration(seconds: 129), () {
    _errors.add('Timed out waiting for desktop frames');
    _write();
    exit(2);
  });
  try {
    final prefs = MemoryPreferences();
    await LocalLibrary(prefs).save(const Library(linkedAccount: 42));
    final local = LocalAppearance(prefs);
    const appearance = Appearance(
      mode: AppearanceMode.dark,
      sidebarExpanded: true,
    );
    await local.save(appearance);
    final docs = MemoryDocuments();
    final previews = File('build/preview-icons.json');
    if (previews.existsSync()) {
      final icons =
          jsonDecode(previews.readAsStringSync()) as Map<String, dynamic>;
      final now = DateTime.now().toUtc();
      for (final entry in icons.entries) {
        docs.values[entry.key] = CachedDocument(
          body: entry.value as String,
          checkedAt: now,
          expiresAt: now.add(const Duration(hours: 1)),
          lifetime: const Duration(hours: 1),
        );
      }
    }
    final feeds = SampleFeeds()..games = 2000;
    final client = GameDocuments(feeds);
    final state = AtlasState(
      api: DeadlockApi(ResourceCache(docs, client)),
      updates: JournalController(MemoryJournal(), UpdateFeed(client)),
      local: LocalLibrary(prefs),
      detectAccount: () async => null,
    );
    await state.start();
    final container = ProviderContainer(
      overrides: [
        appearanceRepositoryProvider.overrideWithValue(local),
        atlasProvider.overrideWithValue(state),
      ],
    );
    runApp(
      UncontrolledProviderScope(container: container, child: const AtlasApp()),
    );
    await _wait(1700);
    final size = _clientSize();
    _measurements['window'] = size;
    _measurements['games'] = feeds.games;
    _measurements['fixtures'] = previews.existsSync();
    final mode = Platform.environment['ATLAS_WINDOW_PROBE'] ?? 'all';
    // SC_MAXIMIZE changes the hidden window's presentation state. The steady
    // run skips it to preserve the same conditions as older frame samples.
    if (mode == 'rank') {
      await _rankDrag(state);
    } else if (mode == 'items') {
      state.select(Section.catalog);
      await _wait(400);
      _widget<SegmentedButton<bool>>().onSelectionChanged!({true});
      await _wait(1650);
      _measurements['shop'] =
          (await state.api.items().open().last).value.shop.length;
      await _measureDrags(size);
    } else if (mode != 'steady') {
      await _initial(mode);
    }
    if (mode != 'all' && mode != 'steady') {
      _measurements['complete'] = true;
      _write();
      timer.cancel();
      exit(_errors.isEmpty ? 0 : 1);
    }
    for (final section in [...Section.values, Section.profile]) {
      state.select(section);
      await _wait(265);
    }
    _widget<BattlePager>().onSize(50);
    await _wait(1550);
    await _sample('navigation', () async {
      for (var i = 0; i < 2; i++) {
        for (final section in [...Section.values.skip(1), Section.profile]) {
          state.select(section);
          await _wait(230);
        }
      }
    });
    await _sample('sidebar', () async {
      for (var i = 0; i < 10; i++) {
        await container
            .read(appearanceProvider.notifier)
            .apply(appearance.copyWith(sidebarExpanded: i.isOdd));
        await _wait(275);
      }
    });
    await _sample('scroll', () async {
      final scroll = _widget<CustomScrollView>(const Key('history-scroll'))
          .controller!;
      for (var i = 0; i < 4; i++) {
        await scroll.animateTo(
          i.isEven ? scroll.position.maxScrollExtent : 0,
          duration: const Duration(milliseconds: 640),
          curve: Curves.easeInOut,
        );
      }
    });
    await _measureDrags(size);
    state.select(Section.guides);
    await _wait(1450);
    final chooser = _element(
      (w) =>
          w is LumaSelect<int?> &&
          w.searchKey == const Key('guide-hero-search'),
    );
    final menu =
        (_element((w) => w is RawMenuAnchor, root: chooser).widget
                as RawMenuAnchor)
            .controller;
    await _sample('heroMenu', () async {
      for (var i = 0; i < 8; i++) {
        menu.open();
        await _wait(205);
        if (!menu.isOpen) throw StateError('Cannot open hero menu');
        menu.close();
        await _wait(165);
        if (menu.isOpen) throw StateError('Cannot close hero menu');
      }
    });
    state.select(Section.settings);
    await _wait(1450);
    await _sample('density', () async {
      for (var i = 0; i < 6; i++) {
        await container
            .read(appearanceProvider.notifier)
            .apply(appearance.copyWith(compact: i.isEven));
        await _wait(400);
      }
    });
    _measurements['historyRequests'] = feeds.paths
        .where((p) => p.endsWith('match-history'))
        .length;
    _measurements['complete'] = true;
    _write();
    timer.cancel();
    exit(_errors.isEmpty ? 0 : 1);
  } on Object catch (e, s) {
    _errors.add('$e\n$s');
    _write();
    exit(1);
  }
}
