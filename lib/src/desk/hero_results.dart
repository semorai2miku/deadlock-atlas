import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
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
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final history = widget.history;
    final ordered = _all ? history.allHeroes : history.recentHeroes;
    return AlertDialog(
      title: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text('常用英雄'),
          DropdownButton<bool>(
            value: _all,
            isDense: true,
            underline: const SizedBox.shrink(),
            items: [
              DropdownMenuItem(
                value: false,
                child: Text('近 ${history.recent.length} 场'),
              ),
              DropdownMenuItem(
                value: true,
                child: Text('全部收录 (${history.games.length})'),
              ),
            ],
            onChanged: (value) => setState(() => _all = value ?? false),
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
          child: const Text('关闭'),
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
                  '${history.total} 场  ·  ${history.wins} 胜 ${history.losses} 负',
                  style: context.type.bodySmall,
                ),
              ],
            ),
          ),
          Text(history.percentage, style: context.type.titleMedium),
          const SizedBox(width: 12),
          IconButton(
            tooltip: '查看出装',
            onPressed: onBuild ?? () => Navigator.pop(context, id),
            icon: const Icon(Icons.layers_outlined),
          ),
        ],
      ),
    );
  }
}
