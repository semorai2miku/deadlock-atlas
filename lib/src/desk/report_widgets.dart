import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/reports.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

/// 名字可以在记分板出现之后补到，不让 Steam 资料延迟挡住整场比赛。
class ReportData {
  const ReportData(this.match, this.profiles, this.focus);
  final MatchReport match;
  final Map<int, PublicProfile> profiles;
  final int? focus;

  bool highlighted(Participant player) =>
      focus != null && player.account == focus;
  String name(BuildContext context, Participant player) {
    final value = profiles[player.account]?.name;
    if (value != null && value.isNotEmpty) return value;
    return player.account?.toString() ?? context.l10n.anonymous;
  }

  Participant? player(int? slot, int? account) {
    final bySlot = match.bySlot(slot);
    if (bySlot != null) return bySlot;
    final id = account ?? focus;
    if (id != null) {
      final known = match.players.where((p) => p.account == id).firstOrNull;
      if (known != null) return known;
    }
    return match.players.firstOrNull;
  }
}

Color teamColor(BuildContext context, int side) {
  final dark = context.colors.brightness == Brightness.dark;
  return switch (side) {
    0 => dark ? const Color(0xFF89BFFF) : const Color(0xFF2462B5),
    1 => dark ? const Color(0xFFF6B474) : const Color(0xFFA35812),
    _ => context.colors.onSurfaceVariant,
  };
}

String sideName(BuildContext context, int? side) => switch (side) {
  0 => context.l10n.firstTeam,
  1 => context.l10n.secondTeam,
  _ => context.l10n.noTeam,
};

String percentText(double? ratio) =>
    ratio == null ? '—' : '${ratio.toStringAsFixed(1)}%';

class TeamLabel extends StatelessWidget {
  const TeamLabel(this.side, {super.key});
  final int side;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        height: 14,
        width: 4,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(2),
          color: teamColor(context, side),
        ),
      ),
      const SizedBox(width: 8),
      Text(
        sideName(context, side),
        style: context.type.titleSmall?.copyWith(
          color: teamColor(context, side),
        ),
      ),
    ],
  );
}

class ParticipantTitle extends StatelessWidget {
  const ParticipantTitle(
    this.data,
    this.player, {
    this.link = false,
    super.key,
  });
  final ReportData data;
  final Participant player;
  final bool link;

  @override
  Widget build(BuildContext context) {
    final hero = AtlasScope.of(context).heroName(player.hero);
    final account = player.account;
    final name = data.name(context, player);
    return Tooltip(
      message: account == null
          ? hero
          : '$name  ·  $account${link ? context.l10n.profileLink : ''}',
      child: Row(
        children: [
          HeroIcon(player.hero, size: 32),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.titleSmall?.copyWith(
                    color: data.highlighted(player)
                        ? context.colors.primary
                        : null,
                  ),
                ),
                Text(
                  player.level == null ? hero : '$hero  ·  Lv.${player.level}',
                  style: context.type.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ReportEmpty extends StatelessWidget {
  const ReportEmpty(this.message, {super.key});
  final String message;
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(child: LumaStatus.empty(title: message)),
  );
}

class ReportPlayerPicker extends StatelessWidget {
  const ReportPlayerPicker(
    this.data,
    this.selected,
    this.onSelect, {
    super.key,
  });
  final ReportData data;
  final Participant selected;
  final ValueChanged<Participant> onSelect;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 8,
    children: [
      for (final side in [0, 1, -1])
        if (data.match.team(side).isNotEmpty)
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: teamColor(context, side).withValues(alpha: 0.09),
            ),
            padding: const EdgeInsets.all(4),
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final player in data.match.team(side))
                  Tooltip(
                    message:
                        '${data.name(context, player)} · ${AtlasScope.of(context).heroName(player.hero)}',
                    child: Material(
                      borderRadius: BorderRadius.circular(10),
                      color: selected == player
                          ? teamColor(context, side)
                          : Colors.transparent,
                      child: InkWell(
                        key: ValueKey(
                          'pick-player-${data.match.players.indexOf(player)}',
                        ),
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => onSelect(player),
                        child: Semantics(
                          selected: selected == player,
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: HeroIcon(player.hero, size: 34),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
    ],
  );
}
