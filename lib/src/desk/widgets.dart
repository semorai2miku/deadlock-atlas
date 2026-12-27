import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'package:luma/foundation.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/deadlock/query.dart';
import 'package:luma/src/desk/motion.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

String messageFor(BuildContext context, Object? problem) {
  if (problem is! ResourceFailure) return context.l10n.noLocalData;
  if (problem.status == 404) return context.l10n.missingRecords;
  return switch (problem.kind) {
    FailureKind.offline => context.l10n.offline,
    FailureKind.unavailable => context.l10n.serviceBusy,
    FailureKind.restricted => context.l10n.privateRecord,
    FailureKind.throttled =>
      problem.retryAfter == null
          ? context.l10n.rateLimited
          : context.l10n.retrySeconds(problem.retryAfter!.inSeconds + 1),
    FailureKind.invalid => context.l10n.invalidResponse,
  };
}

String two(int value) => value.toString().padLeft(2, '0');
String dateText(DateTime time, {bool withYear = false}) {
  final local = time.toLocal();
  final date = '${two(local.month)}-${two(local.day)}';
  if (withYear) return '${local.year}-$date';
  return '$date  ${two(local.hour)}:${two(local.minute)}';
}

String durationText(int? seconds) =>
    seconds == null ? '—' : '${two(seconds ~/ 60)}:${two(seconds % 60)}';
String amount(int? n) => n == null
    ? '—'
    : n.toString().replaceAllMapped(
        RegExp(r'(\d)(?=(\d{3})+$)'),
        (m) => '${m[1]},',
      );
Color winColor(BuildContext context) =>
    context.colors.brightness == Brightness.dark
    ? const Color(0xFF69DABD)
    : const Color(0xFF087967);
Color lossColor(BuildContext context) =>
    context.colors.brightness == Brightness.dark
    ? const Color(0xFFFF9DA7)
    : const Color(0xFFBD4052);

void notifyUser(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// 每次只订阅一个明确的资源。切换玩家后旧订阅的事件无法写入新页面。
class QueryView<T> extends StatefulWidget {
  const QueryView({
    required this.query,
    required this.builder,
    this.onData,
    this.fallback,
    this.refreshKey = 0,
    this.pauseWhenHidden = false,
    super.key,
  });
  final QuerySource<T> query;
  final Widget Function(
    BuildContext context,
    Snapshot<T> result,
    VoidCallback refresh,
  )
  builder;
  final void Function(T data)? onData;
  final Widget Function(
    BuildContext context,
    Object? problem,
    VoidCallback retry,
  )?
  fallback;
  final int refreshKey;
  final bool pauseWhenHidden;
  @override
  State<QueryView<T>> createState() => _QueryViewState<T>();
}

class _QueryViewState<T> extends State<QueryView<T>> {
  StreamSubscription<Snapshot<T>>? _listener;
  Snapshot<T>? _snapshot;
  Object? _error;
  bool _busy = false;
  bool _paused = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncVisibility();
  }

  void _syncVisibility() {
    _paused = widget.pauseWhenHidden && !TickerMode.valuesOf(context).enabled;
    final listener = _listener;
    if (listener == null || listener.isPaused == _paused) return;
    if (_paused) {
      listener.pause();
    } else {
      listener.resume();
    }
  }

  @override
  void initState() {
    super.initState();
    _start(false);
  }

  @override
  void didUpdateWidget(QueryView<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pauseWhenHidden != widget.pauseWhenHidden) _syncVisibility();
    if (oldWidget.query.identity != widget.query.identity) {
      _snapshot = null;
      _start(false);
    } else if (oldWidget.refreshKey != widget.refreshKey) {
      _start(true);
    }
  }

  void _start(bool force) {
    unawaited(_listener?.cancel());
    _busy = true;
    _error = null;
    _listener = widget.query
        .open(force: force)
        .listen(
          (data) {
            setState(() {
              _snapshot = data;
              _busy = data.refreshing;
            });
            if (!data.refreshing) widget.onData?.call(data.value);
          },
          onError: (Object error) {
            setState(() {
              _error = error;
              _snapshot = null;
              _busy = false;
            });
          },
        );
    if (_paused) _listener?.pause();
  }

  void _refresh() {
    if (!_busy) setState(() => _start(true));
  }

  @override
  void dispose() {
    unawaited(_listener?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = _snapshot;
    if (data == null) {
      if (widget.fallback != null) {
        return widget.fallback!(context, _error, _refresh);
      }
      final status = _error == null
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: LumaStatus.loading(title: context.l10n.loadingRecords),
            )
          : LumaStatus.failure(
              title: messageFor(context, _error),
              retry: _refresh,
            );
      return Center(child: SingleChildScrollView(child: status));
    }
    return widget.builder(
      context,
      _busy ? Snapshot(data.value, data.checkedAt, refreshing: true) : data,
      _refresh,
    );
  }
}

class SyncLine extends StatelessWidget {
  const SyncLine(this.snapshot, {super.key});
  final Snapshot<Object?> snapshot;
  @override
  Widget build(BuildContext context) {
    final problem = snapshot.failure;
    if (problem == null && !snapshot.refreshing) return const SizedBox.shrink();
    return Text(
      problem == null
          ? context.l10n.updating
          : context.l10n.lastSynced(
              messageFor(context, problem),
              dateText(snapshot.checkedAt),
            ),
      style: context.type.bodySmall?.copyWith(
        color: problem == null
            ? context.colors.onSurfaceVariant
            : context.colors.error,
      ),
    );
  }
}

/// 让 Flutter 按资源地址和目标像素复用图像及正在进行的解码任务。
/// 清理本地资料会递增 revision，旧缓存键不能再给新页面提供图片。
typedef _ImageKey = ({String uri, ResourceCache cache, int revision});

class _AtlasImageProvider extends ImageProvider<_ImageKey> {
  const _AtlasImageProvider(this.key);
  final _ImageKey key;

  @override
  Future<_ImageKey> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(key);

  @override
  ImageStreamCompleter loadImage(_ImageKey key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _read(key, decode), scale: 1);

  Future<ui.Codec> _read(_ImageKey key, ImageDecoderCallback decode) async {
    final response = await key.cache.load(PublicResource(Uri.parse(key.uri)));
    final data = jsonDecode(response.document.body);
    if (data is! String) throw const FormatException('Invalid cached icon');
    final bytes = base64Decode(data);
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }
}

class AtlasImage extends StatelessWidget {
  const AtlasImage(
    this.uri, {
    this.size = 40,
    this.decodeSize,
    this.maxPixels = 512,
    this.radius = 10,
    this.label = '?',
    this.fit = BoxFit.cover,
    this.loading,
    this.fallback,
    super.key,
  });
  final String? uri;
  final String label;
  final double size;

  /// 图标随窗口缩放时，可用最大显示尺寸作为解码尺寸，复用同一份内存缓存。
  final double? decodeSize;
  final int maxPixels;
  final double radius;
  final BoxFit fit;
  final Widget? loading;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final url = uri;
    final placeholder =
        fallback ??
        ColoredBox(
          color: context.luma.inset,
          child: Center(
            child: Text(
              label.isEmpty ? '?' : label.characters.first,
              style: context.type.titleMedium?.copyWith(
                color: context.colors.primary,
              ),
            ),
          ),
        );
    final desk = AtlasScope.read(context);
    final width =
        ((decodeSize ?? size) * MediaQuery.devicePixelRatioOf(context))
            .ceil()
            .clamp(32, maxPixels);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox.square(
        dimension: size,
        child: url == null
            ? placeholder
            : Image(
                image: ResizeImage.resizeIfNeeded(
                  width,
                  null,
                  _AtlasImageProvider((
                    uri: url,
                    cache: desk.api.cache,
                    revision: desk.revision,
                  )),
                ),
                fit: fit,
                frameBuilder: (context, child, frame, _) =>
                    frame == null ? loading ?? const SizedBox.shrink() : child,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}

/// 技能贴图通常是白色透明轮廓，两种主题都需要固定的深色背景。
class ItemIcon extends StatelessWidget {
  const ItemIcon(
    this.item, {
    this.size = 40,
    this.decodeSize,
    this.radius = 10,
    super.key,
  });
  final ItemEntry? item;
  final double size;
  final double? decodeSize;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final ability = item?.isAbility == true;
    final icon = AtlasImage(
      item?.image,
      label: item?.name ?? '?',
      size: ability ? size * .78 : size,
      decodeSize: decodeSize,
      radius: ability ? 0 : radius,
      fit: BoxFit.contain,
    );
    if (!ability) return icon;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFF283344),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: icon,
    );
  }
}

/// 战绩仅列出使用过的英雄，出装页使用完整的可选英雄列表。
class HeroChoice extends StatelessWidget {
  const HeroChoice({
    required this.value,
    required this.ids,
    required this.onChanged,
    this.includeAll = false,
    super.key,
  });
  final List<int> ids;
  final int? value;
  final ValueChanged<int?> onChanged;
  final bool includeAll;
  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    return LumaSelect<int?>(
      value: value,
      options: [if (includeAll) null, ...ids],
      width: includeAll ? 166 : 208,
      menuWidth: 248,
      label: (id) => id == null ? context.l10n.allHeroes : desk.heroName(id),
      leading: (id) => id == null
          ? const SizedBox.square(
              dimension: 26,
              child: Icon(Icons.groups_outlined, size: 21),
            )
          : HeroIcon(id, size: 26),
      accent: includeAll && value != null,
      optionKey: (id) => Key('hero-option-$id'),
      searchKey: Key(includeAll ? 'filter-hero-search' : 'guide-hero-search'),
      searchHint: context.l10n.searchHero,
      matches: (id, text) =>
          id != null &&
          (desk.heroes[id]?.matches(text) ?? desk.heroName(id).contains(text)),
      onChanged: onChanged,
    );
  }
}

class HeroIcon extends StatelessWidget {
  const HeroIcon(this.id, {this.size = 40, super.key});
  final int id;
  final double size;
  @override
  Widget build(BuildContext context) {
    final state = AtlasScope.of(context);
    return Tooltip(
      message: state.heroName(id),
      child: AtlasImage(
        state.heroes[id]?.icon,
        label: state.heroes[id]?.name ?? '?',
        size: size,
        radius: size * .24,
      ),
    );
  }
}

class PageHead extends StatelessWidget {
  const PageHead(this.title, {this.trailing, this.back, super.key});
  final String title;
  final Widget? trailing;
  final VoidCallback? back;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: context.luma.gap),
    child: Row(
      children: [
        if (back != null)
          IconButton(
            onPressed: back,
            tooltip: context.l10n.back,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
        Expanded(
          child: Text(
            title,
            style: context.type.headlineSmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

class ReadingPage extends StatelessWidget {
  const ReadingPage({required this.children, super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) =>
      ListView(padding: const EdgeInsets.only(bottom: 26), children: children);
}

class PageRouteFrame extends StatelessWidget {
  const PageRouteFrame({
    required this.title,
    required this.body,
    this.action,
    this.onBack,
    super.key,
  });
  final String title;
  final Widget body;
  final Widget? action;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Padding(
            padding: EdgeInsets.all(
              MediaQuery.sizeOf(context).width < 700 ? 14 : 30,
            ),
            child: Column(
              children: [
                PageHead(
                  title,
                  back: onBack ?? () => Navigator.of(context).pop(),
                  trailing: action,
                ),
                Expanded(child: body),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

void pushPage(BuildContext context, Widget screen) =>
    openDetail(context, screen);

Future<bool> ask(
  BuildContext context,
  String title,
  String body,
  String verb,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(verb),
          ),
        ],
      ),
    ) ??
    false;
