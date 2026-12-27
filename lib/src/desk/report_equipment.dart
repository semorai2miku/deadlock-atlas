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
import 'package:luma/src/l10n/strings.dart';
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
        LumaPanel(child: Text(context.l10n.noPlayerLoadout))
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
            title: context.l10n.purchasesAndSkills,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error == null)
                  const LinearProgressIndicator()
                else
                  TextButton(
                    onPressed: retry,
                    child: Text(
                      context.l10n.retryWiki(messageFor(context, error)),
                    ),
                  ),
                for (final change in player.items)
                  Text(
                    context.l10n.unknownEvent(
                      durationText(change.time),
                      change.id,
                    ),
                  ),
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
                  child: Text(context.l10n.playerMatches),
                ),
            ],
          ),
          const SizedBox(height: 8),
          AttributeGrid(
            [
              stat('K / D / A', p.performance.kda),
              stat(context.l10n.netWorth, amount(p.performance.souls)),
              stat(context.l10n.playerDamage, amount(p.damage)),
              stat(context.l10n.objectDamage, amount(p.combat.objective)),
              stat(context.l10n.damageTaken, amount(p.taken)),
              stat(context.l10n.healing, amount(p.healing)),
              stat(context.l10n.hitRate, percentText(p.combat.accuracy)),
              stat(context.l10n.headshotRate, percentText(p.combat.headshots)),
              stat(
                context.l10n.lastHitsDenies,
                '${amount(p.lastHits)} / ${amount(p.denies)}',
              ),
              stat(context.l10n.healingAllies, amount(p.teamHealing)),
              stat(context.l10n.barriers, amount(p.shielding)),
              stat(context.l10n.mitigated, amount(p.mitigated)),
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
                context.l10n.participantMeta(
                  percentText(data.match.participation(p)),
                  amount(data.match.soulsPerMinute(p)),
                ),
                style: context.type.bodySmall,
              ),
              if (p.bulletKills != null ||
                  p.abilityKills != null ||
                  p.meleeKills != null)
                Text(
                  context.l10n.killBreakdown(
                    p.bulletKills ?? '—',
                    p.abilityKills ?? '—',
                    p.meleeKills ?? '—',
                  ),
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
          title: context.l10n.purchasesAndSkills,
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
                        _Group.all => context.l10n.all,
                        _Group.items => context.l10n.onlyItems,
                        _Group.skills => context.l10n.onlySkills,
                      }),
                      selected: _filter == group,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _filter = group),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (history.isEmpty) Text(context.l10n.noSuchRecords),
              for (final event in history) _EventLine(event, widget.catalog),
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
    final name = entry?.name ?? context.l10n.unknownResource(event.id);
    final target = catalog.byId[event.imbued];
    final label = event.type.label(context);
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
