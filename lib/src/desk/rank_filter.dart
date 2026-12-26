import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

class RankFilter extends StatelessWidget {
  const RankFilter(this.value, this.onChange, {super.key});
  final RankSpan value;
  final ValueChanged<RankSpan> onChange;

  static Future<void> open(
    BuildContext context,
    RankSpan value,
    ValueChanged<RankSpan> onChange,
  ) async {
    final next = await showDialog<RankSpan>(
      context: context,
      builder: (dialog) => _RankDialog(value),
    );
    if (context.mounted && next != null) onChange(next);
  }

  @override
  Widget build(BuildContext context) => Tooltip(
    message: '按双方队伍的平均段位筛选',
    child: OutlinedButton.icon(
      key: const Key('meta-rank'),
      onPressed: () => open(context, value, onChange),
      icon: value.all
          ? const Icon(Icons.military_tech_outlined, size: 19)
          : _Badge(value.low! ~/ 10),
      label: Text(value.label, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
  );
}

class _Badge extends StatelessWidget {
  const _Badge(this.tier);
  final int tier;

  @override
  Widget build(BuildContext context) => AtlasImage(
    DeadlockApi.rankIcon(PlayerRank(tier, 0, null), tierOnly: true),
    size: 24,
    label: PlayerRank.tiers[tier],
  );
}

class _RankDialog extends StatefulWidget {
  const _RankDialog(this.initial);
  final RankSpan initial;
  @override
  State<_RankDialog> createState() => _RankDialogState();
}

class _RankDialogState extends State<_RankDialog> {
  late int _low = widget.initial.low ?? 11;
  late int _high = widget.initial.high ?? 116;
  late bool _all = widget.initial.all;
  RankSpan get _value => _all ? const RankSpan.all() : RankSpan(_low, _high);

  void _choose(RankSpan value) => setState(() {
    _all = value.all;
    _low = value.low ?? 11;
    _high = value.high ?? 116;
  });

  Widget _endpoint({required bool lower}) => DropdownButton<int>(
    key: Key(lower ? 'rank-min' : 'rank-max'),
    value: lower ? _low : _high,
    isExpanded: true,
    menuMaxHeight: 340,
    borderRadius: BorderRadius.circular(14),
    items: [
      for (var tier = 1; tier <= 11; tier++)
        for (var sub = 1; sub <= 6; sub++)
          DropdownMenuItem(
            value: tier * 10 + sub,
            child: Text(
              PlayerRank(tier, sub, null).name,
              overflow: TextOverflow.ellipsis,
            ),
          ),
    ],
    onChanged: (v) {
      if (v == null) return;
      setState(() {
        _all = false;
        if (lower) {
          _low = v;
          if (_high < v) _high = v;
        } else {
          _high = v;
          if (_low > v) _low = v;
        }
      });
    },
  );

  @override
  Widget build(BuildContext context) => LumaDetailDialog(
    title: const Text('对局段位'),
    maxWidth: 550,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('按双方队伍的平均段位筛选。全部段位包含未定级的对局。', style: context.type.bodySmall),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final preset in [
              const RankSpan.all(),
              RankSpan(91, 116),
              RankSpan(101, 116),
            ])
              ChoiceChip(
                label: Text(preset.label),
                selected:
                    _value.low == preset.low && _value.high == preset.high,
                onSelected: (_) => _choose(preset),
              ),
          ],
        ),
        const Divider(height: 28),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (var tier = 1; tier <= 11; tier++)
              ChoiceChip(
                key: ValueKey('rank-tier-$tier'),
                avatar: _Badge(tier),
                showCheckmark: false,
                label: Text(PlayerRank.tiers[tier]),
                selected: _value.covers(tier),
                onSelected: (_) => _choose(RankSpan.tier(tier)),
              ),
          ],
        ),
        const SizedBox(height: 18),
        Text('自选区间', style: context.type.titleSmall),
        Row(
          children: [
            Expanded(child: _endpoint(lower: true)),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Text('至'),
            ),
            Expanded(child: _endpoint(lower: false)),
          ],
        ),
        Text('已选  ${_value.label}', style: context.type.bodySmall),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        key: const Key('apply-ranks'),
        onPressed: () => Navigator.pop(context, _value),
        child: const Text('应用'),
      ),
    ],
  );
}
