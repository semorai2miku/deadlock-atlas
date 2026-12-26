import 'package:flutter/services.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

class PlayerHeader extends StatelessWidget {
  const PlayerHeader(
    this.account, {
    this.refresh = 0,
    this.title,
    this.leading,
    this.action,
    this.trend = const [],
    super.key,
  });
  final int account;
  final int refresh;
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
        final badge = QueryView<PlayerRank>(
          query: api.rank(account),
          refreshKey: refresh,
          builder: (context, data, _) =>
              _RankBadge(data.value, failure: data.failure),
          fallback: (_, problem, _) => Tooltip(
            message: problem == null ? '正在查询' : messageFor(problem),
            child: Text(
              problem == null ? '查询段位中' : '段位暂不可用',
              style: context.type.bodySmall,
            ),
          ),
        );
        final chart = trend.length < 2 ? null : _RankGraph(trend);
        if (layout.narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (leading != null || action != null)
                Row(children: [?leading, const Spacer(), ?action]),
              identity,
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: badge),
                  if (layout.chart && chart != null) chart,
                ],
              ),
            ],
          );
        }
        return Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 8)],
            Expanded(child: identity),
            const SizedBox(width: 14),
            badge,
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
                name.isEmpty ? '玩家 $account' : name,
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
                  Text('好友代码  $account', style: context.type.bodySmall),
                  const SizedBox(width: 3),
                  Tooltip(
                    message: '复制 Steam ID',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () async {
                        await Clipboard.setData(
                          ClipboardData(
                            text: PlayerId.steam64(account).toString(),
                          ),
                        );
                        if (context.mounted) {
                          notifyUser(context, 'Steam ID 已复制');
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
      if (time != null) '最近天梯记录  ${dateText(time, withYear: true)}',
      if (rank.badge != null) '百分位按已收录的定级玩家计算，不含同段位玩家',
      if (failure != null) messageFor(failure),
    ].join('\n');
    final secondary = context.type.bodySmall?.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    final url = DeadlockApi.rankIcon(rank);
    final basic = DeadlockApi.rankIcon(rank, tierOnly: true);
    return Tooltip(
      message: hint,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (url != null) ...[
            AtlasImage(
              url,
              size: 58,
              radius: 0,
              fit: BoxFit.contain,
              fallback: basic != url
                  ? AtlasImage(
                      basic,
                      size: 58,
                      radius: 0,
                      fit: BoxFit.contain,
                      fallback: const SizedBox.shrink(),
                    )
                  : const SizedBox.shrink(),
            ),
            const SizedBox(width: 9),
          ],
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                rank.name,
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
                      return Text('天梯段位', style: secondary);
                    }
                    final shown = (percentage * 10).floor() / 10;
                    final formatted = shown.toStringAsFixed(
                      shown == shown.toInt() ? 0 : 1,
                    );
                    return Text('超过 $formatted% 的玩家', style: secondary);
                  },
                  fallback: (_, _, _) => Text('天梯段位', style: secondary),
                ),
            ],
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
    String name(int badge) => PlayerRank(badge ~/ 10, badge % 10, null).name;
    final desc =
        '最近 ${badges.length} 场有段位记录的天梯对局\n${name(badges.first)} → ${name(badges.last)}';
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
    final steps = [for (final badge in badges) badge ~/ 10 * 6 + badge % 10];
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
