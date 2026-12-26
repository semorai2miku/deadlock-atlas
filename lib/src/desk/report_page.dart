import 'package:flutter/services.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

void openReport(BuildContext context, int id, {int? account}) {
  pushPage(context, _ReportPage(id, account));
}

class _ReportPage extends StatelessWidget {
  const _ReportPage(this.id, this.account);
  final int id;
  final int? account;
  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    return PageRouteFrame(
      title: '对局 #$id',
      action: IconButton(
        tooltip: '复制比赛号',
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: '$id'));
          if (context.mounted) notifyUser(context, '已复制比赛号');
        },
        icon: const Icon(Icons.copy_rounded),
      ),
      body: QueryView<List<MatchReport>>(
        query: desk.api.match(id),
        builder: (context, snapshot, reload) {
          final match = snapshot.value.firstOrNull;
          if (match == null) {
            return Center(
              child: SingleChildScrollView(
                child: LumaStatus.failure(
                  title: '暂未收录这场比赛',
                  message: '请核对比赛号。刚结束的对局可能需要稍后才能查到。',
                  retry: reload,
                ),
              ),
            );
          }
          return ReadingPage(
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${match.mode}   ·   ${dateText(match.time)}   ·   时长 ${durationText(match.seconds)}',
                    style: context.type.titleMedium,
                  ),
                  TextButton.icon(
                    onPressed: snapshot.refreshing ? null : reload,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('刷新'),
                  ),
                ],
              ),
              if (match.players.length != 12 ||
                  match.players.any((p) => p.team < 0))
                const Text('这场对局的参赛人数或资料不完整，以下显示可用记录。'),
              for (final side in [0, 1]) ...[
                SizedBox(height: context.luma.gap),
                _ScoreTable(match, side, account ?? desk.library.linkedAccount),
              ],
              SizedBox(height: context.luma.gap),
              SyncLine(snapshot),
              const SizedBox(height: 8),
              Text('点击玩家可查看其近期战绩。横线表示该项数据暂不可用。', style: context.type.bodySmall),
            ],
          );
        },
      ),
    );
  }
}

class _ScoreTable extends StatelessWidget {
  const _ScoreTable(this.match, this.side, this.active);
  final MatchReport match;
  final int side;
  final int? active;
  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final won = match.winner == side;
    final known = match.winner != null;
    final members = match.team(side);
    final color = !known
        ? context.colors.primary
        : won
        ? winColor(context)
        : lossColor(context);
    final result = known ? (won ? '胜利' : '失败') : '胜负未知';
    final kills = match.kills(side);
    final dmg = members
        .map((v) => v.damage ?? 0)
        .fold<int>(1, (a, b) => a > b ? a : b);
    final desktopScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LumaPanel(
      title: '队伍 ${side + 1}   ·   $result',
      trailing: Text(
        '${kills ?? '—'} 击杀',
        style: context.type.titleMedium?.copyWith(color: color),
      ),
      child: members.isEmpty
          ? const Text('暂无可用数据')
          : LayoutBuilder(
              builder: (context, limits) {
                final minWidth = 805 * desktopScale;
                final width = limits.maxWidth > minWidth
                    ? limits.maxWidth
                    : minWidth;
                Widget cell(
                  String value, {
                  int flex = 1,
                  bool header = false,
                }) => Expanded(
                  flex: flex,
                  child: Text(
                    value,
                    maxLines: 1,
                    textAlign: TextAlign.end,
                    style: header
                        ? context.type.bodySmall
                        : context.type.bodyMedium?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                  ),
                );
                Widget line(Participant p) {
                  final id = p.account;
                  final focus = id != null && id == active;
                  return Material(
                    color: focus ? context.luma.inset : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: id == null
                          ? null
                          : () {
                              Navigator.pop(context);
                              desk.viewPlayer(id);
                            },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 8,
                          horizontal: 10,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 4,
                              child: Row(
                                children: [
                                  HeroIcon(p.hero, size: 30),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      desk.heroName(p.hero),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.type.titleSmall,
                                    ),
                                  ),
                                  Text(
                                    id?.toString() ?? '—',
                                    style: context.type.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            cell(p.performance.kda, flex: 2),
                            cell(amount(p.performance.souls), flex: 2),
                            Expanded(
                              flex: 2,
                              child: Padding(
                                padding: const EdgeInsets.only(left: 24),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      amount(p.damage),
                                      style: context.type.bodyMedium,
                                    ),
                                    const SizedBox(height: 3),
                                    LinearProgressIndicator(
                                      value: (p.damage ?? 0) / dmg,
                                      color: color,
                                      backgroundColor: context.luma.line,
                                      borderRadius: BorderRadius.circular(2),
                                      minHeight: 3,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            cell(amount(p.taken), flex: 2),
                            cell(amount(p.healing), flex: 2),
                          ],
                        ),
                      ),
                    ),
                  );
                }

                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: width,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 4,
                                child: Text(
                                  '英雄  /  好友代码',
                                  style: context.type.bodySmall,
                                ),
                              ),
                              for (final h in [
                                '击杀 / 死亡 / 助攻',
                                '经济',
                                '玩家伤害',
                                '承伤',
                                '治疗',
                              ])
                                cell(h, flex: 2, header: true),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final p in members) line(p),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
