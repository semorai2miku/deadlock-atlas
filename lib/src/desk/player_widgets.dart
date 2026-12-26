import 'dart:async';

import 'package:flutter/services.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/desk/report_page.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

class PlayerHeader extends StatelessWidget {
  const PlayerHeader(this.account, {this.action, this.refresh = 0, super.key});
  final int account;
  final Widget? action;
  final int refresh;

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final mine = desk.library.linkedAccount == account;
    final nameStyle = context.type.titleLarge;
    Widget name(String? text) => Text(
      text != null && text.isNotEmpty ? text : '玩家 $account',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: nameStyle,
    );
    Widget rank(String text, String tip) => Tooltip(
      message: tip,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.workspace_premium_outlined,
            size: 20,
            color: context.colors.primary,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: context.type.titleSmall,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        final narrow = bounds.maxWidth < 590;
        final badge = QueryView<PlayerRank>(
          query: desk.api.rank(account),
          refreshKey: refresh,
          builder: (context, result, _) {
            final value = result.value;
            final time = value.lastPlayed;
            return rank(
              value.name,
              [
                if (time != null)
                  '最近排位记录 ${dateText(time, withYear: true)}'
                else
                  '最近可查的个人段位',
                if (result.failure != null) messageFor(result.failure),
              ].join('\n'),
            );
          },
          fallback: (_, problem, _) => rank(
            problem == null ? '查询段位中' : '段位暂不可用',
            problem == null ? '正在查询' : messageFor(problem),
          ),
        );
        return Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: context.luma.inset,
              ),
              child: Padding(
                padding: const EdgeInsets.all(13),
                child: Icon(
                  mine ? Icons.person_pin_rounded : Icons.person_rounded,
                  size: 28,
                  color: context.colors.primary,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  QueryView<PublicProfile>(
                    query: desk.api.profile(account),
                    builder: (_, result, _) => name(result.value.name),
                    fallback: (_, _, _) => name(null),
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('好友代码  $account', style: context.type.bodySmall),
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
                  if (narrow) badge,
                ],
              ),
            ),
            if (!narrow) ...[
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 170),
                child: badge,
              ),
              const SizedBox(width: 16),
            ],
            ?action,
          ],
        );
      },
    );
  }
}

class FormStrip extends StatelessWidget {
  const FormStrip(this.history, {required this.account, super.key});
  final MatchHistory history;
  final int account;

  @override
  Widget build(BuildContext context) {
    final records = history.recent;
    final missing = records.length - history.scored;
    return LayoutBuilder(
      builder: (context, bounds) {
        final narrow = bounds.maxWidth < 530;
        final score = Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              history.percentage,
              style: context.type.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                fontSize: 34,
                letterSpacing: -.9,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('近 ${records.length} 场胜率', style: context.type.bodySmall),
                const SizedBox(height: 3),
                Text.rich(
                  TextSpan(
                    style: context.type.titleSmall,
                    children: [
                      TextSpan(
                        text: '${history.wins} 胜',
                        style: TextStyle(color: winColor(context)),
                      ),
                      const TextSpan(text: '  ·  '),
                      TextSpan(
                        text: '${history.losses} 负',
                        style: TextStyle(color: lossColor(context)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
        final timeline = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '全部模式  ·  ${history.scored} 场计入${missing == 0 ? '' : '，$missing 场未计入'}',
                    style: context.type.bodySmall,
                  ),
                ),
                Text('最新 →', style: context.type.bodySmall),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (var i = 0; i < 20; i++)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(left: i == 0 ? 0 : 3),
                      child: i < 20 - records.length
                          ? SizedBox(
                              height: 26,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(5),
                                  color: context.luma.line,
                                ),
                              ),
                            )
                          : _OutcomeCell(records[19 - i], account),
                    ),
                  ),
              ],
            ),
          ],
        );
        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(fit: BoxFit.scaleDown, child: score),
              const SizedBox(height: 14),
              timeline,
            ],
          );
        }
        return Row(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: bounds.maxWidth * .35),
              child: FittedBox(fit: BoxFit.scaleDown, child: score),
            ),
            const SizedBox(width: 30),
            Expanded(child: timeline),
          ],
        );
      },
    );
  }
}

class _OutcomeCell extends StatelessWidget {
  const _OutcomeCell(this.game, this.account);
  final PlayedGame game;
  final int account;
  @override
  Widget build(BuildContext context) {
    final color = switch (game.outcome) {
      Outcome.win => winColor(context),
      Outcome.loss => lossColor(context),
      _ => context.colors.outline,
    };
    final hero = AtlasScope.of(context).heroName(game.hero);
    final icons = switch (game.outcome) {
      Outcome.win => Icons.check_rounded,
      Outcome.loss => Icons.close_rounded,
      _ => Icons.remove_rounded,
    };
    return Tooltip(
      message:
          '${dateText(game.time)}  $hero  ${game.outcome.label}\n${game.performance.kda}',
      child: Material(
        color: color.withValues(alpha: .15),
        borderRadius: BorderRadius.circular(5),
        child: InkWell(
          onTap: () => openReport(context, game.id, account: account),
          borderRadius: BorderRadius.circular(5),
          child: SizedBox(
            height: 26,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Icon(icons, color: color, size: 16),
            ),
          ),
        ),
      ),
    );
  }
}

void steamHelp(BuildContext context) {
  unawaited(
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('如何找到 Steam ID？'),
        content: const SizedBox(
          width: 410,
          child: Text(
            '打开 Steam 的「好友 → 添加好友」，复制你的数字好友代码。\n\n也可以在 Steam 的「账户明细」里复制 17 位 Steam ID，或粘贴带有 /profiles/ 和数字的个人主页链接。\n\n自定义昵称链接不能用来查询。',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('知道了'),
          ),
        ],
      ),
    ),
  );
}
