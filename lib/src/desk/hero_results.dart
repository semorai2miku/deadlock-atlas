import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showHeroResults(BuildContext context, MatchHistory history) async {
  final hero = await showDialog<int>(
    context: context,
    builder: (_) => _ResultsDialog(history),
  );
  if (hero != null && context.mounted) {
    AtlasScope.read(context).showBuilds(hero);
  }
}

class _ResultsDialog extends StatefulWidget {
  const _ResultsDialog(this.history);
  final MatchHistory history;
  @override
  State<_ResultsDialog> createState() => _ResultsDialogState();
}

class _ResultsDialogState extends State<_ResultsDialog> {
  bool _all = true;

  @override
  Widget build(BuildContext context) {
    final history = widget.history;
    final ordered = _all ? history.allHeroes : history.recentHeroes;
    return AlertDialog(
      title: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(context.l10n.mostPlayed),
          LumaSelect<bool>(
            value: _all,
            width: 184,
            menuWidth: 210,
            options: const [true, false],
            label: (all) => all
                ? context.l10n.allHistory(history.games.length)
                : context.l10n.lastGames(history.recent.length),
            onChanged: (value) => setState(() => _all = value),
          ),
        ],
      ),
      content: SizedBox(
        width: 474,
        child: SingleChildScrollView(
          child: LumaGroup(
            children: [
              for (final entry in ordered)
                HeroResultTile(entry.key, entry.value),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.close),
        ),
      ],
    );
  }
}

class HeroResultTile extends StatelessWidget {
  const HeroResultTile(this.id, this.history, {this.onBuild, super.key});
  final VoidCallback? onBuild;
  final int id;
  final Results history;
  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          HeroIcon(id),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(desk.heroName(id), style: context.type.titleSmall),
                Text(
                  context.l10n.historyResult(
                    history.total,
                    history.wins,
                    history.losses,
                  ),
                  style: context.type.bodySmall,
                ),
              ],
            ),
          ),
          Text(history.percentage, style: context.type.titleMedium),
          const SizedBox(width: 12),
          IconButton(
            tooltip: context.l10n.viewBuilds,
            onPressed: onBuild ?? () => Navigator.pop(context, id),
            icon: const Icon(Icons.layers_outlined),
          ),
        ],
      ),
    );
  }
}
