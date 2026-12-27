import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/loadout.dart';
import 'package:luma/src/desk/item_details.dart';
import 'package:luma/src/desk/loadout_skills.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

extension ChangeLabel on ChangeType {
  String label(BuildContext context) => switch (this) {
    ChangeType.purchase => context.l10n.itemGained,
    ChangeType.upgrade => context.l10n.empowered,
    ChangeType.unlock => context.l10n.unlock,
    ChangeType.level => context.l10n.assignPoint,
    ChangeType.removed => context.l10n.remove,
    ChangeType.other => context.l10n.event,
  };
}

/// 时间由整场比赛持有。拖动只刷新时钟，跨过事件时再替换装备和技能快照。
class LoadoutPlayback extends StatelessWidget {
  const LoadoutPlayback({
    required this.loadout,
    required this.catalog,
    required this.hero,
    required this.duration,
    required this.playhead,
    super.key,
  });

  final Loadout loadout;
  final ItemCatalog catalog;
  final int hero;
  final int? duration;
  final ValueNotifier<int?> playhead;

  @override
  Widget build(BuildContext context) {
    final end = (duration ?? 0) > 0 ? duration! : loadout.lastTime;
    void seek(int second) => playhead.value = second.clamp(0, end);
    final names =
        AtlasScope.of(context).heroes[hero]?.skills ?? const <String>[];
    final skills = <int, ItemEntry>{
      for (final name in names)
        if (catalog.byName[name] case final item? when item.isAbility)
          item.id: item,
      for (final change in loadout.skills) change.id: ?catalog.byId[change.id],
    }.values.toList();
    LoadoutFrame? shown;
    Widget? contents;
    return LumaPanel(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      child: ValueListenableBuilder<int?>(
        valueListenable: playhead,
        builder: (context, position, _) {
          final time = (position ?? end).clamp(0, end);
          final frame = loadout.at(time);
          final next = loadout.history.elementAtOrNull(frame.eventIndex + 1);
          if (shown != frame) {
            shown = frame;
            contents = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _EventStrip(loadout.history, frame.eventIndex, catalog, seek),
                const SizedBox(height: 11),
                LumaResponsive(
                  select: (width) => width >= 706,
                  builder: (wide) {
                    final items = _Inventory(frame.inventory, catalog);
                    final order = LoadoutSkills(
                      entries: skills,
                      steps: loadout.skills,
                      frame: frame,
                      onSeek: seek,
                    );
                    return wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 4, child: items),
                              const SizedBox(width: 22),
                              Expanded(flex: 6, child: order),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              items,
                              const SizedBox(height: 18),
                              order,
                            ],
                          );
                  },
                ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Clock(
                time: time,
                duration: end,
                previous: time <= 0
                    ? null
                    : () => seek(
                        frame.time < time
                            ? frame.time
                            : loadout.at(time - 1).time,
                      ),
                next: time >= end ? null : () => seek(next?.time ?? end),
                onSeek: seek,
              ),
              const SizedBox(height: 7),
              contents!,
            ],
          );
        },
      ),
    );
  }
}

class _Clock extends StatelessWidget {
  const _Clock({
    required this.time,
    required this.duration,
    required this.onSeek,
    required this.previous,
    required this.next,
  });
  final int time;
  final int duration;
  final ValueChanged<int> onSeek;
  final VoidCallback? previous;
  final VoidCallback? next;

  @override
  Widget build(BuildContext context) {
    final clock = Text.rich(
      key: const Key('playback-time'),
      TextSpan(
        style: context.type.labelLarge?.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        children: [
          TextSpan(
            text: durationText(time),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: context.colors.primary,
            ),
          ),
          TextSpan(
            text: ' / ${durationText(duration)}',
            style: TextStyle(color: context.colors.onSurfaceVariant),
          ),
        ],
      ),
      maxLines: 1,
    );
    final bar = Row(
      children: [
        _StepButton(
          context.l10n.previousChange,
          Icons.skip_previous_rounded,
          previous,
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 5,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
              activeTrackColor: winColor(context),
              thumbColor: winColor(context),
              inactiveTrackColor: context.colors.outlineVariant,
            ),
            child: Slider(
              key: const Key('loadout-slider'),
              value: time.toDouble(),
              max: duration > 0 ? duration.toDouble() : 1,
              semanticFormatterCallback: (v) => durationText(v.round()),
              onChanged: duration == 0 ? null : (v) => onSeek(v.round()),
            ),
          ),
        ),
        _StepButton(context.l10n.nextChange, Icons.skip_next_rounded, next),
      ],
    );
    final title = Text(context.l10n.matchTime, style: context.type.titleSmall);
    return LumaResponsive(
      select: (width) => width >= 550,
      builder: (wide) => wide
          ? Row(
              children: [
                title,
                const SizedBox(width: 16),
                Expanded(child: bar),
                const SizedBox(width: 16),
                clock,
              ],
            )
          : Column(
              children: [
                Row(
                  children: [
                    title,
                    const SizedBox(width: 8),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FittedBox(fit: BoxFit.scaleDown, child: clock),
                      ),
                    ),
                  ],
                ),
                bar,
              ],
            ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton(this.label, this.icon, this.callback);
  final String label;
  final IconData icon;
  final VoidCallback? callback;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 33,
    child: IconButton(
      tooltip: label,
      icon: Icon(icon, size: 19),
      padding: EdgeInsets.zero,
      onPressed: callback,
    ),
  );
}

/// 左右保留相邻事件。卡片位置固定，未来的变化用较低的对比度表示。
class _EventStrip extends StatelessWidget {
  const _EventStrip(this.events, this.index, this.catalog, this.onSeek);
  final List<LoadoutEvent> events;
  final int index;
  final ItemCatalog catalog;
  final ValueChanged<int> onSeek;

  @override
  Widget build(BuildContext context) => LumaResponsive(
    select: (width) => width >= 575,
    builder: (wide) => Row(
      children: [
        for (final offset in wide ? const [-1, 0, 1] : const [0]) ...[
          if (wide && offset != -1) const SizedBox(width: 9),
          Expanded(child: _entry(context, offset)),
        ],
      ],
    ),
  );

  Widget _entry(BuildContext context, int offset) {
    final at = index + offset;
    final active = offset == 0;
    final change = at < 0 ? null : events.elementAtOrNull(at);
    final item = catalog.byId[change?.id];
    final color = change?.type == ChangeType.removed
        ? lossColor(context)
        : winColor(context);
    final muted = context.colors.onSurfaceVariant;
    final radius = BorderRadius.circular(10);
    final heading = change == null
        ? ''
        : item?.name ?? context.l10n.unknownResource(change.id);
    return Material(
      color: active ? color.withValues(alpha: .105) : context.luma.inset,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        key: ValueKey('change-$offset'),
        onTap: change == null ? null : () => onSeek(change.time),
        child: SizedBox(
          height:
              58 *
              (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, 2.0),
          child: change == null
              ? Center(
                  child: Text(
                    offset > 0 ? context.l10n.lastChange : context.l10n.start,
                    style: context.type.bodySmall?.copyWith(color: muted),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: [
                      ItemIcon(item, size: 34, radius: 7),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              heading,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.type.titleSmall?.copyWith(
                                color: active ? color : muted,
                              ),
                            ),
                            Text(
                              change.type.label(context),
                              maxLines: 1,
                              style: context.type.bodySmall?.copyWith(
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        durationText(change.time),
                        style: context.type.labelMedium?.copyWith(
                          color: active ? color : muted,
                          fontFeatures: const [FontFeature.tabularFigures()],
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

class _Inventory extends StatelessWidget {
  const _Inventory(this.items, this.catalog);
  final List<ItemEntry> items;
  final ItemCatalog catalog;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        context.l10n.heldItems(items.length),
        style: context.type.titleSmall,
      ),
      const SizedBox(height: 10),
      LayoutBuilder(
        builder: (context, bounds) {
          final columns = bounds.maxWidth >= 268 ? 6 : 4;
          const gap = 6.0;
          final size = ((bounds.maxWidth - gap * (columns - 1)) / columns)
              .clamp(1.0, 60.0);
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (var i = 0; i < 12 || i < items.length; i++)
                if (i >= items.length)
                  Container(
                    width: size,
                    height: size,
                    decoration: BoxDecoration(
                      color: context.luma.inset,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: context.luma.line.withValues(alpha: .38),
                      ),
                    ),
                  )
                else
                  Tooltip(
                    message: items[i].name,
                    child: InkWell(
                      key: ValueKey('inventory-${items[i].id}'),
                      onTap: () =>
                          showItem(context, items[i], catalog: catalog),
                      borderRadius: BorderRadius.circular(9),
                      child: ItemIcon(
                        items[i],
                        size: size,
                        radius: 9,
                        decodeSize: 60,
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    ],
  );
}
