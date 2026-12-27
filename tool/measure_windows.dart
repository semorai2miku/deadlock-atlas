// 只在独立的 Windows Profile 入口运行。使用内存库和模拟账号，不写用户资料。
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:luma/foundation.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/app/appearance_controller.dart';
import 'package:luma/src/app/atlas_app.dart';
import 'package:luma/src/app/providers.dart';
import 'package:luma/src/app/window_caption.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:luma/src/appearance/local_appearance.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas_storage/wiki_archive.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/update_feed.dart';
import 'package:luma/src/desk/battle_filters.dart';
import 'package:luma/src/desk/battle_history.dart';
import 'package:luma/src/desk/field/board.dart';
import 'package:luma/src/desk/field/markers.dart';
import 'package:luma/src/desk/guide_details.dart';
import 'package:luma/src/desk/item_board.dart';
import 'package:luma/src/desk/journal_controller.dart';
import 'package:luma/src/desk/loadout_playback.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../test/support/sample_feeds.dart';
import '../test/support/wiki_data.dart';
import 'preview_feeds.dart';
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
  final scaffold = _element((w) => w is WindowCaption);
  final view = View.of(scaffold);
  final physical = scaffold.size! * view.devicePixelRatio;
  return '${physical.width.round()}x${physical.height.round()}';
}

Future<void> _desktop(ProviderContainer container, Appearance current) async {
  keepProbeHidden();
  const channel = MethodChannel('dev.semorai.luma/desktop');
  if (await channel.invokeMethod<String>('installLanguage') != null) {
    throw StateError('An isolated copy inherited the installer language');
  }
  final accent = await channel.invokeMethod<int>('accent');
  if (accent == null || (accent >> 24) != 0xFF) {
    throw StateError('No Windows theme color');
  }
  _measurements['accent'] = accent.toRadixString(16);
  await container
      .read(appearanceProvider.notifier)
      .apply(current.copyWith(minimizeOnClose: true));
  for (final target in ['taskbar', 'tray']) {
    await channel.invokeMethod<void>('togglePin');
    await _wait(320);
    final result = await Process.run('powershell.exe', [
      '-NoProfile',
      '-NonInteractive',
      '-File',
      'tool/windows/resize_sample.ps1',
      '-RunnerId',
      '$pid',
      '-CloseAction',
      target,
    ]);
    if (result.exitCode != 0) throw StateError(result.stderr.toString());
    _measurements[target] = jsonDecode(result.stdout.toString()) as Object;
  }
  _measurements['complete'] = _errors.isEmpty;
  _write();
  // Minimize-to-tray is still enabled. Explicit quit must bypass that setting.
  await channel.invokeMethod<void>('quit');
  await _wait(4500);
  throw StateError('Explicit quit did not close the test process');
}

Future<void> _initial(String mode) async {
  final binding = WidgetsBinding.instance;
  keepProbeHidden();
  final viewport = _element((w) => w is WindowCaption);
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
      throw StateError('Viewport not restored: $size -> ${_clientSize()}');
    }
  }
}

/// 使用 12 组 120 件装备测量编辑页首次进入、返回及再次进入。
Future<void> _editorOpen(AtlasState state) async {
  final catalog = (await state.api.items().open().last).value;
  final demo = SavedGuide(72, -74, 'Workshop', '', [
    for (var g = 0; g < 12; g++)
      GuideSection(
        'Group ${g + 1}',
        [for (var i = 0; i < 10; i++) catalog.shop[g * 10 + i].id],
        '',
        optional: g.isOdd,
      ),
  ]);
  await state.change((library) => library.put(demo));
  state.showSavedGuides();
  await _wait(1450);
  for (final phase in ['editorFirst', 'editorAgain']) {
    final open = _widget<InkWell>(const Key('stored-true-72--74'));
    await _sample(phase, () async {
      final watch = Stopwatch()..start();
      open.onTap!();
      await WidgetsBinding.instance.endOfFrame;
      _measurements['${phase}FirstFrameMs'] = watch.elapsedMilliseconds;
      await _wait(480);
      final input = _widget<TextField>(const Key('guide-name'));
      if (input.controller?.text != 'Workshop') {
        throw StateError('Missing saved guide');
      }
      final route = _element((w) => w.key == const Key('guide-name'));
      var controls = 0, items = 0;
      void count(Element element) {
        if (element.widget is IconButton) controls++;
        if (element.widget is ItemIcon) items++;
        element.visitChildren(count);
      }

      count(_element((w) => w is GuideDetails && w.personal));
      _measurements['${phase}Buttons'] = controls;
      _measurements['${phase}Gear'] = items;
      if (items == 0 || items >= 120) {
        throw StateError('Invalid editor viewport');
      }
      Navigator.of(route).pop();
      await _wait(240);
    });
  }
}

/// 在独立窗口内连续绘制多条往返曲线，检查绘制时的底图复用。
Future<void> _tacticsDrag(AtlasState state) async {
  state.select(Section.catalog);
  await _wait(960);
  final binding = WidgetsBinding.instance;
  var pointer = 72;
  RenderBox render(String key) =>
      _element((w) => w.key == Key(key)).findRenderObject()! as RenderBox;
  Future<void> tap(String key) async {
    final box = render(key);
    final point = box.localToGlobal(box.size.center(Offset.zero));
    binding.handlePointerEvent(
      PointerDownEvent(pointer: ++pointer, position: point),
    );
    binding.handlePointerEvent(
      PointerUpEvent(pointer: pointer, position: point),
    );
    await _wait(460);
  }

  await tap('wiki-map');
  await tap('field-plan');
  await tap('plan-route');
  final plan =
      (_element((w) => w is FieldBoard && w.plan != null).widget as FieldBoard)
          .plan!;
  final surface = render('field-surface');
  final center = surface.localToGlobal(surface.size.center(Offset.zero));
  final side = surface.size.shortestSide;
  Widget markers() => _element(
    (w) =>
        w is CustomPaint &&
        w.painter is SitePainter &&
        (w.painter! as SitePainter).clock == null,
  ).widget;
  var replaced = 0;
  await _wait(1200);
  await _sample('drawRoutes', () async {
    for (var i = 0; i < 12; i++) {
      final origin = center + Offset(-side * .32, (i - 5.5) * side * .045);
      binding.handlePointerEvent(
        PointerDownEvent(pointer: ++pointer, position: origin),
      );
      var previous = origin;
      var layer = markers();
      for (var j = 1; j <= 52; j++) {
        final point =
            origin +
            Offset(
              j * side * .64 / 52,
              math.sin(j * math.pi / 13) * side * .073,
            );
        binding.handlePointerEvent(
          PointerMoveEvent(
            pointer: pointer,
            position: point,
            delta: point - previous,
          ),
        );
        previous = point;
        await _wait(8);
        final current = markers();
        if (!identical(layer, current)) replaced++;
        layer = current;
      }
      binding.handlePointerEvent(
        PointerUpEvent(pointer: pointer, position: previous),
      );
      await _wait(65);
    }
  });
  _measurements['redrawnBoards'] = replaced;
  _measurements['routes'] = plan.current.lines.length;
  if (plan.current.lines.length != 12 ||
      plan.current.lines.any((l) => l.points.length <= 2)) {
    throw StateError('Route count or curvature changed');
  }
}

/// 从战斗目录进入抗性试算，依次快速拖动所有滑块。
Future<void> _calculatorDrag(AtlasState state) async {
  state.select(Section.catalog);
  await _wait(900);
  final binding = WidgetsBinding.instance;
  final tab = _element((w) => w.key == const Key('wiki-combat'));
  final target = tab.findRenderObject()! as RenderBox;
  final center = target.localToGlobal(target.size.center(Offset.zero));
  binding.handlePointerEvent(PointerDownEvent(pointer: 40, position: center));
  binding.handlePointerEvent(PointerUpEvent(pointer: 40, position: center));
  await _wait(640);
  _widget<InkWell>(const Key('wiki-topic-resists')).onTap!();
  await _wait(1450);
  Slider control(int index) => _widget<Slider>(ValueKey('example-$index'));
  final stationary = control(0);
  final peaks = <double>[];
  final stops = <double>[];
  await _sample('calculatorDrag', () async {
    for (final index in [1, 2, 3, 0]) {
      final slider = _element(
        (w) => w is Slider && w.key == ValueKey('example-$index'),
      );
      final box = slider.findRenderObject()! as RenderBox;
      final origin = box.localToGlobal(Offset(0, box.size.height / 2));
      final pointer = 41 + index;
      var last = origin;
      var highest = 0.0;
      binding.handlePointerEvent(
        PointerDownEvent(pointer: pointer, position: last),
      );
      for (var i = 1; i <= 120; i++) {
        final fraction = 1 - ((i % 60) - 30).abs() / 30;
        final point = origin + Offset(box.size.width * fraction, 0);
        binding.handlePointerEvent(
          PointerMoveEvent(
            pointer: pointer,
            position: point,
            delta: point - last,
          ),
        );
        last = point;
        await _wait(8);
        final value = (slider.widget as Slider).value;
        if (value > highest) highest = value;
      }
      binding.handlePointerEvent(
        PointerUpEvent(pointer: pointer, position: last),
      );
      await _wait(90);
      if (index == 1) {
        _measurements['sameIdleSlider'] = identical(stationary, control(0));
      }
      final end = control(index);
      peaks.add(highest);
      stops.add(end.value);
      if (highest < end.max * .95 || end.value != end.min) {
        throw StateError(
          'Slider $index missed limits: $highest / ${end.value}',
        );
      }
    }
  });
  _measurements['peaks'] = peaks;
  _measurements['stops'] = stops;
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

/// 在本进程里从百人榜进入第一名的天梯战绩，再进入这一局的个人数据。
Future<void> _review(AtlasState state, PreviewFeeds feeds) async {
  feeds.catalog = (await state.api.items().open().last).value;
  feeds.rankedPlayers = 207;
  state.showHeroRanking(1);
  await _wait(1650);
  final list = _widget<CustomScrollView>(const Key('ladder-list')).controller!;
  if (list.position.maxScrollExtent <= 0) throw StateError('Empty ranking');
  await _sample('ladderScroll', () async {
    for (var i = 0; i < 4; i++) {
      await list.animateTo(
        i.isEven ? list.position.maxScrollExtent : 0,
        duration: const Duration(milliseconds: 860),
        curve: Curves.easeInOut,
      );
      if (i.isEven && list.offset < 2000) {
        throw StateError('Ranking did not scroll');
      }
    }
  });
  final queries = feeds.paths
      .where((p) => p.endsWith('/scoreboards/players'))
      .length;
  _measurements['rankingQueries'] = queries;
  if (queries != 1) throw StateError('Ranking queries: $queries');
  final top = _element((w) => w.key == const Key('ladder-player-42'));
  (_element((w) => w is InkWell, root: top).widget as InkWell).onTap!();
  await _wait(1050);
  final history = _element((w) => w is BattleHistory);
  final game = _element(
    (w) =>
        w is InkWell &&
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('match-'),
    root: history,
  );
  (game.widget as InkWell).onTap!();
  await _wait(750);
  _widget<InkWell>(const Key('report-inspect-0')).onTap!();
  await _wait(550);
  final control = _element(
    (w) => w is Slider && w.key == const Key('loadout-slider'),
  );
  await Scrollable.ensureVisible(control, alignment: .38);
  await _wait(1450);
  final playback = _widget<LoadoutPlayback>();
  _measurements['skillEvents'] = playback.loadout.skills.length;
  _measurements['allEvents'] = playback.loadout.history.length;
  final before = feeds.requests.length;
  await _scrub(control);
  final extra = feeds.paths
      .skip(before)
      .where(
        (p) =>
            p.endsWith('/metadata') ||
            p.endsWith('/items') ||
            p.endsWith('/match-history'),
      )
      .length;
  _measurements['extraReviewQueries'] = extra;
  if (extra != 0) throw StateError('Additional review queries: $extra');
}

Future<void> _scrub(Element slider) async {
  final box = slider.findRenderObject()! as RenderBox;
  final origin = box.localToGlobal(Offset(22, box.size.height / 2));
  final distance = box.size.width - 44;
  final binding = WidgetsBinding.instance;
  final end = (slider.widget as Slider).max;
  var highest = 0.0;
  var lowest = end;
  var previous = origin;
  await _sample('reviewDrag', () async {
    binding.handlePointerEvent(PointerDownEvent(pointer: 23, position: origin));
    for (var i = 0; i < 240; i++) {
      final part = 1 - ((i % 60) - 30).abs() / 30;
      final point = origin + Offset(distance * part, 0);
      binding.handlePointerEvent(
        PointerMoveEvent(pointer: 23, position: point, delta: point - previous),
      );
      previous = point;
      await _wait(8);
      final value = (slider.widget as Slider).value;
      if (value > highest) highest = value;
      if (value < lowest) lowest = value;
    }
    binding.handlePointerEvent(PointerUpEvent(pointer: 23, position: previous));
  });
  _measurements['playedSeconds'] = [lowest, highest, end];
  if (lowest > end * .1 || highest < end * .9) {
    throw StateError('Scrub failed: $lowest / $highest / $end');
  }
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
      minimizeOnClose: false,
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
    final mode = Platform.environment['ATLAS_WINDOW_PROBE'] ?? 'all';
    final wiki = WikiArchive.open('assets/wiki/atlas.sqlite');
    if (wiki == null) throw StateError('Missing bundled WIKI in project root');
    seedGuide(docs, wiki);
    final feeds = PreviewFeeds()..games = 2000;
    final client = GameDocuments(feeds);
    final state = AtlasState(
      api: DeadlockApi(ResourceCache(docs, client), wiki: wiki),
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
    // SC_MAXIMIZE changes the hidden window's presentation state. The steady
    // run skips it to preserve the same conditions as older frame samples.
    if (mode == 'history') {
      keepProbeHidden();
      state.select(Section.profile);
      await _wait(1550);
      for (final language in AppLanguage.values) {
        await container
            .read(appearanceProvider.notifier)
            .apply(appearance.copyWith(language: language));
        await _wait(650);
        final view = _widget<CustomScrollView>(const Key('history-scroll'));
        final position = view.controller!.position;
        final rows = <Element>[];
        void collect(Element element) {
          if ((element.widget.key?.toString() ?? '').contains('match-1')) {
            rows.add(element);
          }
          element.visitChildren(collect);
        }

        collect(_element((w) => w == view));
        final pager = _element((w) => w is BattlePager).size!;
        final client = _element((w) => w is WindowCaption).size!;
        _measurements[language.name] = {
          'viewport': position.viewportDimension,
          'needScroll': position.maxScrollExtent,
          'rowCount': rows.length,
          'last': rows.isEmpty ? null : rows.last.widget.key.toString(),
          'pagerHeight': pager.height,
          'client': [client.width, client.height],
        };
      }
    } else if (mode == 'editor') {
      keepProbeHidden();
      await _editorOpen(state);
    } else if (mode == 'tactics') {
      keepProbeHidden();
      await _tacticsDrag(state);
    } else if (mode == 'calculator') {
      keepProbeHidden();
      await _calculatorDrag(state);
    } else if (mode == 'theme') {
      keepProbeHidden();
      for (final section in Section.values) {
        state.select(section);
        await _wait(255);
      }
      state.select(Section.settings);
      await _wait(1500);
      await _sample('theme', () async {
        for (var i = 0; i < 10; i++) {
          await container
              .read(appearanceProvider.notifier)
              .apply(
                appearance.copyWith(
                  mode: i.isEven ? AppearanceMode.light : AppearanceMode.dark,
                ),
              );
          await _wait(385);
        }
      });
    } else if (mode.startsWith('maintenance')) {
      keepProbeHidden();
      if (mode.startsWith('maintenance-tray')) {
        await container
            .read(appearanceProvider.notifier)
            .apply(
              appearance.copyWith(
                minimizeOnClose: true,
                language: mode.endsWith('-en')
                    ? AppLanguage.en
                    : AppLanguage.zh,
              ),
            );
        await const MethodChannel('dev.semorai.luma/desktop')
            .invokeMethod<void>('closeWindow');
        await _wait(350);
      }
      if (mode.endsWith('-remove')) {
        state.exitChecks.add(() => ExitSafety.unsaved);
      }
      _measurements['awaitingExit'] = mode;
      _measurements['process'] = pid;
      _write();
      await _wait(20000);
      throw StateError('The wizard did not close the test client');
    } else if (mode == 'desktop') {
      await _desktop(container, appearance);
    } else if (mode == 'review') {
      await _review(state, feeds);
    } else if (mode == 'rank') {
      await _rankDrag(state);
    } else if (mode == 'items') {
      state.select(Section.catalog);
      // Verify the first WIKI tab actually mounted the grid we are measuring.
      await _wait(2050);
      final items = _widget<ItemBoard>().catalog.shop.length;
      if (items < 100) throw StateError('Incomplete shop with $items items');
      _measurements['shop'] = items;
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
