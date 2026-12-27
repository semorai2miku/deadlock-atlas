import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

/// The board always has a finite viewport. On small screens the inspector
/// follows it in the same scroll view instead of opening another route.
class FieldSplit extends StatelessWidget {
  const FieldSplit({
    required this.board,
    required this.panel,
    this.footer,
    super.key,
  });
  final Widget board;
  final Widget? footer;
  final Widget panel;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final width =
            (box.maxWidth * .307).clamp(314.0, 408.0) * scale.clamp(.98, 1.26);
        final gap = context.luma.gap;
        final side = DecoratedBox(
          decoration: BoxDecoration(
            color: context.colors.surfaceContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: panel,
          ),
        );
        if (box.maxWidth < width + 312 ||
            box.maxHeight < 328 ||
            MediaQuery.paddingOf(context).bottom > 0) {
          final timeline = footer == null
              ? 0.0
              : box.maxWidth < 400 || scale > 1.28
              ? 110.0
              : 60.0;
          final height = min(
            box.maxWidth,
            box.maxHeight - timeline,
          ).clamp(225.0, 600.0);
          return SingleChildScrollView(
            primary: false,
            padding: EdgeInsets.only(
              bottom: 24 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: height, child: board),
                ?footer,
                SizedBox(height: gap),
                side,
              ],
            ),
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Column(
                children: [
                  Expanded(child: board),
                  ?footer,
                ],
              ),
            ),
            SizedBox(width: gap),
            SizedBox(
              width: width,
              child: SingleChildScrollView(
                primary: false,
                padding: const EdgeInsets.only(bottom: 12),
                child: side,
              ),
            ),
          ],
        );
      },
    );
  }
}

class FieldTitle extends StatelessWidget {
  const FieldTitle(this.title, {this.trailing, super.key});
  final String title;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: context.type.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      ?trailing,
    ],
  );
}

class FieldChoice extends StatelessWidget {
  const FieldChoice(
    this.title, {
    required this.active,
    required this.onPressed,
    this.icon,
    super.key,
  });
  final String title;
  final bool active;
  final VoidCallback onPressed;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: active
          ? colors.secondaryContainer
          : colors.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      child: Semantics(
        selected: active,
        button: true,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 17,
                    color: active ? colors.primary : colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.labelLarge?.copyWith(
                      fontWeight: active ? FontWeight.bold : FontWeight.w500,
                      color: active
                          ? colors.onSecondaryContainer
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class FieldTimeline extends StatefulWidget {
  const FieldTimeline({
    required this.second,
    required this.duration,
    required this.seek,
    this.initialSpeed = 5,
    this.pauseSignal = 0,
    this.previous,
    this.next,
    super.key,
  });
  final int second;
  final int duration;
  final ValueChanged<int> seek;
  final int initialSpeed;
  final int pauseSignal;
  final Widget? previous;
  final Widget? next;
  @override
  State<FieldTimeline> createState() => _FieldTimelineState();
}

class _FieldTimelineState extends State<FieldTimeline>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  late int _speed = widget.initialSpeed;
  int _start = 0;
  bool _running = false;
  static const _speeds = [1, 5, 15, 30];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.valuesOf(context).enabled) _pause();
  }

  void _pause() {
    if (!_running) return;
    _ticker.stop();
    _running = false;
  }

  void _play() {
    _start = widget.second == widget.duration ? 0 : widget.second;
    if (_start != widget.second) widget.seek(_start);
    _running = true;
    _ticker.start();
  }

  void _tick(Duration elapsed) {
    final next = (_start + elapsed.inMilliseconds * _speed ~/ 1000).clamp(
      0,
      widget.duration,
    );
    if (next >= widget.duration) setState(_pause);
    if (next != widget.second) widget.seek(next);
  }

  @override
  void didUpdateWidget(FieldTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration ||
        oldWidget.pauseSignal != widget.pauseSignal) {
      _pause();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = context.l10n;
    final stamp = Text(
      '${durationText(widget.second)} / ${durationText(widget.duration)}',
      style: context.type.labelLarge?.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final play = IconButton(
      key: const Key('field-play'),
      tooltip: _running ? label.fieldPause : label.fieldPlay,
      icon: Icon(
        _running
            ? Icons.pause_circle_filled_rounded
            : Icons.play_circle_fill_rounded,
        color: context.colors.primary,
        size: 29,
      ),
      onPressed: () => setState(_running ? _pause : _play),
    );
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [?widget.previous, play, ?widget.next],
    );
    final speed = TextButton(
      key: const Key('field-speed'),
      onPressed: () {
        setState(() {
          _speed = _speeds[(_speeds.indexOf(_speed) + 1) % _speeds.length];
          if (_running) {
            _pause();
            _play();
          }
        });
      },
      child: Tooltip(message: label.fieldSpeed, child: Text('$_speed×')),
    );
    final slider = Slider(
      key: const Key('field-slider'),
      value: widget.second.toDouble(),
      max: widget.duration.toDouble(),
      semanticFormatterCallback: (v) => durationText(v.round()),
      onChangeStart: (_) => setState(_pause),
      onChanged: (v) => widget.seek(v.round()),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: LayoutBuilder(
        builder: (context, b) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final steps = widget.previous != null;
          if (b.maxWidth < (steps ? 485 : 400) || scale > 1.28) {
            final fitsStamp = b.maxWidth >= (steps ? 230 : 140) + 130 * scale;
            return Column(
              children: [
                Row(
                  children: [
                    controls,
                    if (fitsStamp)
                      Expanded(child: Center(child: stamp))
                    else
                      const Spacer(),
                    speed,
                  ],
                ),
                if (!fitsStamp) stamp,
                slider,
              ],
            );
          }
          return Row(
            children: [
              controls,
              Expanded(child: slider),
              stamp,
              speed,
            ],
          );
        },
      ),
    );
  }
}
