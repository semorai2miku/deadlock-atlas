import 'dart:async';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/desk/game_labels.dart';
import 'package:luma/src/desk/report_page.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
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
    return LumaResponsive(
      select: (width) => width < 530,
      builder: (narrow) {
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
                Text(
                  context.l10n.recentWinRate(records.length),
                  style: context.type.bodySmall,
                ),
                const SizedBox(height: 3),
                Text.rich(
                  TextSpan(
                    style: context.type.titleSmall,
                    children: [
                      TextSpan(
                        text: context.l10n.winsOnly(history.wins),
                        style: TextStyle(color: winColor(context)),
                      ),
                      const TextSpan(text: '  ·  '),
                      TextSpan(
                        text: context.l10n.lossesOnly(history.losses),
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
                        ? context.l10n.recentRecord(
                            records.length,
                            history.percentage,
                            history.wins,
                            history.losses,
                          )
                        : context.l10n.lastGames(records.length),
                    style: context.type.bodySmall,
                  ),
                ),
                Text(context.l10n.latestArrow, style: context.type.bodySmall),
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
              constraints: const BoxConstraints(maxWidth: 180),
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
          '${dateText(game.time)}  $hero  ${context.l10n.outcome(game.outcome)}\n${game.performance.kda}',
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
        title: Text(context.l10n.findSteamId),
        content: SizedBox(width: 410, child: Text(context.l10n.findIdDetails)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.l10n.gotIt),
          ),
        ],
      ),
    ),
  );
}
