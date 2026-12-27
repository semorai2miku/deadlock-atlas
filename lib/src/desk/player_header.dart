import 'package:flutter/services.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/desk/game_labels.dart';
import 'package:luma/src/desk/rank_icon.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class PlayerHeader extends StatelessWidget {
  const PlayerHeader(
    this.account, {
    this.refresh = 0,
    this.showRank = true,
    this.title,
    this.leading,
    this.action,
    this.trend = const [],
    super.key,
  });
  final int account;
  final int refresh;
  final bool showRank;
  final String? title;
  final Widget? leading;
  final Widget? action;
  final List<int> trend;

  @override
  Widget build(BuildContext context) {
    final api = AtlasScope.read(context).api;
    return LumaResponsive(
      select: (width) => (
        narrow: width < 650,
        chart: width >= 820 || (width >= 370 && width < 650),
      ),
      builder: (layout) {
        final identity = QueryView<PublicProfile>(
          query: api.profile(account),
          refreshKey: refresh,
          builder: (_, data, _) => _Identity(account, data.value, title: title),
          fallback: (_, _, _) => _Identity(account, null, title: title),
        );
        final badge = showRank
            ? QueryView<PlayerRank>(
                query: api.rank(account),
                refreshKey: refresh,
                builder: (context, data, _) =>
                    _RankBadge(data.value, failure: data.failure),
                fallback: (_, problem, _) => Tooltip(
                  message: problem == null
                      ? context.l10n.playerSearching
                      : messageFor(context, problem),
                  child: Text(
                    problem == null
                        ? context.l10n.checkingRank
                        : context.l10n.rankUnavailable,
                    style: context.type.bodySmall,
                  ),
                ),
              )
            : null;
        final chart = !showRank || trend.length < 2 ? null : _RankGraph(trend);
        if (layout.narrow) {
          // Keep the player name and friend code on a full row on phones.
          final actionsByRank =
              badge != null && !layout.chart && leading == null;
          final inlineAction =
              leading == null && !actionsByRank && (title == null || !showRank);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (inlineAction)
                Row(
                  children: [
                    Expanded(child: identity),
                    ?action,
                  ],
                )
              else ...[
                if (!actionsByRank && (leading != null || action != null))
                  Row(children: [?leading, const Spacer(), ?action]),
                identity,
              ],
              if (badge != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: badge),
                    if (layout.chart && chart != null) chart,
                    if (actionsByRank) ?action,
                  ],
                ),
              ],
            ],
          );
        }
        return Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 8)],
            Expanded(child: identity),
            if (badge != null) ...[const SizedBox(width: 14), badge],
            if (layout.chart && chart != null) ...[
              const SizedBox(width: 22),
              chart,
            ],
            if (action != null) ...[const SizedBox(width: 16), action!],
          ],
        );
      },
    );
  }
}

class _Identity extends StatelessWidget {
  const _Identity(this.account, this.profile, {required this.title});
  final int account;
  final PublicProfile? profile;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final name = profile?.name ?? '';
    final avatar = profile?.avatar;
    final size = title == null ? 50.0 : 54.0;
    return Row(
      children: [
        AtlasImage(
          avatar,
          size: size,
          radius: 12,
          fallback: ColoredBox(
            color: context.luma.selection,
            child: Center(
              child: name.isEmpty
                  ? Icon(
                      Icons.person_rounded,
                      color: context.colors.primary,
                      size: 28,
                    )
                  : Text(
                      name.characters.first.toUpperCase(),
                      style: context.type.headlineSmall?.copyWith(
                        color: context.colors.primary,
                      ),
                    ),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name.isEmpty ? context.l10n.playerNumber(account) : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: title == null
                    ? context.type.titleLarge
                    : context.type.headlineSmall?.copyWith(fontSize: 26),
              ),
              const SizedBox(height: 3),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (title != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Text(
                        title!,
                        style: context.type.labelMedium?.copyWith(
                          color: context.colors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  Text(
                    context.l10n.friendCode(account),
                    style: context.type.bodySmall,
                  ),
                  const SizedBox(width: 3),
                  Tooltip(
                    message: context.l10n.copySteamId,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () async {
                        await Clipboard.setData(
                          ClipboardData(
                            text: PlayerId.steam64(account).toString(),
                          ),
                        );
                        if (context.mounted) {
                          notifyUser(context, context.l10n.steamIdCopied);
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          Icons.copy_rounded,
                          size: 14,
                          color: context.colors.outline,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RankBadge extends StatelessWidget {
  const _RankBadge(this.rank, {this.failure});
  final PlayerRank rank;
  final Object? failure;

  @override
  Widget build(BuildContext context) {
    final time = rank.lastPlayed;
    final hint = [
      if (time != null)
        context.l10n.mostRecentRank(dateText(time, withYear: true)),
      if (rank.badge != null) context.l10n.percentileHelp,
      if (failure != null) messageFor(context, failure),
    ].join('\n');
    final secondary = context.type.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    return Tooltip(
      message: hint,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          RankIcon(rank, size: 58),
          const SizedBox(width: 9),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.rankName(rank),
                  style: context.type.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (rank.badge != null)
                  QueryView<RankDistribution>(
                    query: AtlasScope.read(context).api.distribution(),
                    builder: (context, data, _) {
                      final percentage = data.value.below(rank.badge);
                      if (percentage == null) {
                        return Text(context.l10n.ladderRank, style: secondary);
                      }
                      final shown = (percentage * 10).floor() / 10;
                      final formatted = shown.toStringAsFixed(
                        shown == shown.toInt() ? 0 : 1,
                      );
                      return Text(
                        context.l10n.abovePlayers(formatted),
                        style: secondary,
                      );
                    },
                    fallback: (_, _, _) =>
                        Text(context.l10n.ladderRank, style: secondary),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RankGraph extends StatelessWidget {
  const _RankGraph(this.badges);
  final List<int> badges;
  @override
  Widget build(BuildContext context) {
    final name = context.l10n.badgeName;
    final desc = context.l10n.rankMovement(
      badges.length,
      name(badges.first),
      name(badges.last),
    );
    return Tooltip(
      message: desc,
      child: Semantics(
        label: desc,
        child: CustomPaint(
          size: const Size(126, 40),
          painter: _Trend(badges, context.colors.primary),
        ),
      ),
    );
  }
}

class _Trend extends CustomPainter {
  const _Trend(this.badges, this.color);
  final List<int> badges;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // 段位从 VI 跨到下一大段 I 时相邻，不能把十进位编码的差当成实际升幅。
    final steps = badges.map(PlayerRank.indexOf).toList();
    final lo = steps.reduce((a, b) => a < b ? a : b);
    final hi = steps.reduce((a, b) => a > b ? a : b);
    final span = (hi - lo).clamp(3, 66);
    final unit = (size.height - 10) / span;
    final center = (hi + lo) / 2;
    final points = [
      for (var i = 0; i < steps.length; i++)
        Offset(
          4 + (size.width - 8) * i / (steps.length - 1),
          size.height / 2 - (steps[i] - center) * unit,
        ),
    ];
    final path = Path()..addPolygon(points, false);
    final pen = Paint()
      ..color = color
      ..strokeWidth = 1.7
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, pen);
    pen.style = PaintingStyle.fill;
    for (final point in points) {
      canvas.drawCircle(point, point == points.last ? 3.4 : 1.75, pen);
    }
  }

  @override
  bool shouldRepaint(_Trend oldDelegate) =>
      oldDelegate.badges != badges || oldDelegate.color != color;
}
