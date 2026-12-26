import 'dart:async';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/desk/report_page.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

class FormStrip extends StatelessWidget {
  const FormStrip(
    this.history, {
    required this.account,
    this.stripOnly = false,
    super.key,
  });
  final MatchHistory history;
  final int account;
  final bool stripOnly;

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
                    stripOnly
                        ? '近 ${records.length} 场胜率  ${history.percentage}  ·  ${history.wins} 胜 ${history.losses} 负'
                        : '全部模式  ·  ${history.scored} 场计入${missing == 0 ? '' : '，$missing 场未计入'}',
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
        if (stripOnly) return timeline;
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
