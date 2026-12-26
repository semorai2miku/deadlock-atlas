import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:luma/foundation.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/deadlock/query.dart';
import 'package:luma/src/desk/state.dart';
import 'package:material_ui/material_ui.dart';

String messageFor(Object? problem) {
  if (problem is! ResourceFailure) return '暂时无法读取本机数据，请稍后重试';
  if (problem.status == 404) return '暂无公开记录，请检查编号或稍后再试';
  return switch (problem.kind) {
    FailureKind.offline => '无法连接数据服务，请检查网络',
    FailureKind.unavailable => '数据服务暂时不可用，请稍后重试',
    FailureKind.restricted => '当前资料无法公开访问',
    FailureKind.throttled =>
      problem.retryAfter == null
          ? '查询频繁，请稍后再试'
          : '查询频繁，约 ${problem.retryAfter!.inSeconds + 1} 秒后可重试',
    FailureKind.invalid => '数据暂时无法识别，请稍后再试',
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
    super.key,
  });
  final Query<T> query;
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
  @override
  State<QueryView<T>> createState() => _QueryViewState<T>();
}

class _QueryViewState<T> extends State<QueryView<T>> {
  StreamSubscription<Snapshot<T>>? _listener;
  Snapshot<T>? _snapshot;
  Object? _error;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _start(false);
  }

  @override
  void didUpdateWidget(QueryView<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query.resource.key != widget.query.resource.key ||
        oldWidget.query.cache != widget.query.cache) {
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
          ? const Padding(
              padding: EdgeInsets.all(24),
              child: LumaStatus.loading(title: '正在读取资料'),
            )
          : LumaStatus.failure(title: messageFor(_error), retry: _refresh);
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
    final prefix = snapshot.refreshing
        ? '正在更新'
        : problem != null
        ? '上次同步'
        : '已同步';
    return Text(
      '${problem == null ? '' : '${messageFor(problem)} · '}$prefix ${dateText(snapshot.checkedAt)}',
      style: context.type.bodySmall?.copyWith(
        color: problem == null
            ? context.colors.onSurfaceVariant
            : context.colors.error,
      ),
    );
  }
}

class AtlasImage extends StatefulWidget {
  const AtlasImage(
    this.uri, {
    this.size = 40,
    this.radius = 10,
    this.label = '?',
    this.fit = BoxFit.cover,
    super.key,
  });
  final String? uri;
  final String label;
  final double size;
  final double radius;
  final BoxFit fit;
  @override
  State<AtlasImage> createState() => _AtlasImageState();
}

class _AtlasImageState extends State<AtlasImage> {
  Future<Uint8List>? _load;
  String? _uri;
  ResourceCache? _cache;
  void _connect() {
    final uri = widget.uri;
    if (_uri == uri) return;
    _uri = uri;
    _load = uri == null ? null : _bytes(_cache!, uri);
  }

  static Future<Uint8List> _bytes(ResourceCache cache, String uri) async {
    final r = await cache.load(PublicResource(Uri.parse(uri)));
    return base64Decode(jsonDecode(r.document.body) as String);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cache = AtlasScope.of(context).api.cache;
    if (cache != _cache) {
      _cache = cache;
      _uri = null;
    }
    _connect();
  }

  @override
  void didUpdateWidget(AtlasImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _connect();
  }

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: context.luma.inset,
      child: Center(
        child: Text(
          widget.label.isEmpty ? '?' : widget.label.characters.first,
          style: context.type.titleMedium?.copyWith(
            color: context.colors.primary,
          ),
        ),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: SizedBox.square(
        dimension: widget.size,
        child: FutureBuilder<Uint8List>(
          key: ValueKey(widget.uri),
          future: _load,
          builder: (context, state) => state.hasData
              ? Image.memory(
                  state.data!,
                  fit: widget.fit,
                  cacheWidth:
                      (widget.size * MediaQuery.devicePixelRatioOf(context))
                          .ceil()
                          .clamp(32, 512),
                  errorBuilder: (_, _, _) => placeholder,
                )
              : placeholder,
        ),
      ),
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
            tooltip: '返回',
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

void pushPage(BuildContext context, Widget screen) {
  unawaited(
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => screen)),
  );
}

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
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(verb),
          ),
        ],
      ),
    ) ??
    false;
