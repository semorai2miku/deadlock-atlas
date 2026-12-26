import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/loadout.dart';
import 'package:luma/src/atlas/reports.dart';
import 'package:luma/src/desk/attribute_grid.dart';
import 'package:luma/src/desk/item_details.dart';
import 'package:luma/src/desk/loadout_playback.dart';
import 'package:luma/src/desk/profile.dart';
import 'package:luma/src/desk/report_widgets.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// 个人结算来自同一份比赛记录，在图鉴下载前也可使用。
class ReportEquipment extends StatelessWidget {
  const ReportEquipment(
    this.data,
    this.player,
    this.select,
    this.playhead, {
    super.key,
  });
  final ReportData data;
  final Participant player;
  final ValueChanged<Participant> select;
  final ValueNotifier<int?> playhead;

  @override
  Widget build(BuildContext context) {
    final gap = context.luma.gap * .7;
    final picker = Padding(
      padding: EdgeInsets.only(bottom: gap),
      child: ReportPlayerPicker(data, player, select),
    );
    final details = <Widget>[
      _PlayerTotals(data, player),
      SizedBox(height: gap),
      if (player.items.isEmpty)
        const LumaPanel(child: Text('本场没有公开这位玩家的装备或加点记录。'))
      else
        QueryView<ItemCatalog>(
          query: AtlasScope.of(context).api.items(),
          builder: (context, snapshot, _) => _ItemHistory(
            key: ValueKey(player),
            record: player,
            catalog: snapshot.value,
            duration: data.match.seconds,
            playhead: playhead,
          ),
          fallback: (context, error, retry) => LumaPanel(
            title: '购买与加点记录',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error == null)
                  const LinearProgressIndicator()
                else
                  TextButton(
                    onPressed: retry,
                    child: Text('${messageFor(error)}，重试图鉴'),
                  ),
                for (final change in player.items)
                  Text('${durationText(change.time)}    资源 #${change.id}'),
              ],
            ),
          ),
        ),
      SizedBox(height: gap),
    ];
    return LayoutBuilder(
      builder: (context, bounds) {
        final pinned = bounds.maxWidth >= 684 && bounds.maxHeight >= 385;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (pinned) picker,
            Expanded(
              child: SingleChildScrollView(
                key: const PageStorageKey('equipment-scroll'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [if (!pinned) picker, ...details],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PlayerTotals extends StatelessWidget {
  const _PlayerTotals(this.data, this.player);
  final ReportData data;
  final Participant player;
  @override
  Widget build(BuildContext context) {
    final p = player;
    final account = p.account;
    PropertyLine stat(String name, String value) =>
        (label: name, value: value, detail: '');
    return LumaPanel(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: ParticipantTitle(data, p)),
              if (account != null)
                TextButton(
                  onPressed: () => openPlayerHistory(context, account),
                  child: const Text('玩家战绩'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          AttributeGrid(
            [
              stat('K / D / A', p.performance.kda),
              stat('经济', amount(p.performance.souls)),
              stat('玩家伤害', amount(p.damage)),
              stat('目标伤害', amount(p.combat.objective)),
              stat('承受伤害', amount(p.taken)),
              stat('治疗', amount(p.healing)),
              stat('命中率', percentText(p.combat.accuracy)),
              stat('爆头率', percentText(p.combat.headshots)),
              stat('正补 / 反补', '${amount(p.lastHits)} / ${amount(p.denies)}'),
              stat('队友治疗', amount(p.teamHealing)),
              stat('提供屏障', amount(p.shielding)),
              stat('减免伤害', amount(p.mitigated)),
            ],
            minWidth: 130,
            dense: true,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 24,
            runSpacing: 4,
            children: [
              Text(
                '参团率  ${percentText(data.match.participation(p))}      每分钟经济  ${amount(data.match.soulsPerMinute(p))}',
                style: context.type.bodySmall,
              ),
              if (p.bulletKills != null ||
                  p.abilityKills != null ||
                  p.meleeKills != null)
                Text(
                  '击杀来源    子弹 ${p.bulletKills ?? '—'}    技能 ${p.abilityKills ?? '—'}    近战 ${p.meleeKills ?? '—'}',
                  style: context.type.bodySmall,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

enum _Group { all, items, skills }

class _ItemHistory extends StatefulWidget {
  const _ItemHistory({
    required this.record,
    required this.catalog,
    required this.duration,
    required this.playhead,
    super.key,
  });
  final Participant record;
  final ItemCatalog catalog;
  final int? duration;
  final ValueNotifier<int?> playhead;

  @override
  State<_ItemHistory> createState() => _ItemHistoryState();
}

class _ItemHistoryState extends State<_ItemHistory> {
  _Group _filter = _Group.all;
  late Loadout _loadout = Loadout(widget.record.items, widget.catalog);

  @override
  void didUpdateWidget(_ItemHistory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.catalog != widget.catalog ||
        oldWidget.record != widget.record) {
      _loadout = Loadout(widget.record.items, widget.catalog);
    }
  }

  bool _accept(LoadoutEvent event) {
    final skill = widget.catalog.byId[event.id]?.isAbility;
    return switch (_filter) {
      _Group.all => true,
      _Group.skills => skill == true,
      _Group.items => skill == false,
    };
  }

  @override
  Widget build(BuildContext context) {
    final history = _loadout.history.where(_accept).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LoadoutPlayback(
          loadout: _loadout,
          catalog: widget.catalog,
          hero: widget.record.hero,
          duration: widget.duration,
          playhead: widget.playhead,
        ),
        SizedBox(height: context.luma.gap),
        LumaPanel(
          key: const Key('purchase-log'),
          title: '购买与加点记录',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final group in _Group.values)
                    ChoiceChip(
                      label: Text(switch (group) {
                        _Group.all => '全部',
                        _Group.items => '只看装备',
                        _Group.skills => '只看技能',
                      }),
                      selected: _filter == group,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _filter = group),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (history.isEmpty) const Text('暂无这类记录'),
              for (final event in history) _EventLine(event, widget.catalog),
              const SizedBox(height: 8),
              Text(
                '装备按未记录移除的物品推算。合成消耗与出售在公开记录中都记为移除，属性以当前图鉴为准。',
                style: context.type.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EventLine extends StatelessWidget {
  const _EventLine(this.event, this.catalog);
  final LoadoutEvent event;
  final ItemCatalog catalog;

  @override
  Widget build(BuildContext context) {
    final entry = catalog.byId[event.id];
    final name = entry?.name ?? '资源 #${event.id}';
    final target = catalog.byId[event.imbued];
    final label = event.type.label;
    return InkWell(
      onTap: entry == null
          ? null
          : () => showItem(context, entry, catalog: catalog),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            SizedBox(
              width: 58,
              child: Text(
                durationText(event.time),
                style: context.type.bodySmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            ItemIcon(entry, size: 30, radius: 6),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                target == null ? name : '$name · ${target.name}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: context.type.labelMedium?.copyWith(
                color: event.type == ChangeType.removed
                    ? context.colors.onSurfaceVariant
                    : context.colors.primary,
              ),
            ),
            if (entry != null)
              const Icon(Icons.chevron_right_rounded, size: 16),
          ],
        ),
      ),
    );
  }
}
