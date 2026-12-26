import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/desk/rank_icon.dart';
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
    message: value.all
        ? '按双方队伍的平均段位筛选，含未定级对局'
        : value.low == value.high
        ? value.label
        : '${PlayerRank.badgeName(value.low!)} 至 ${PlayerRank.badgeName(value.high!)}',
    child: OutlinedButton(
      key: const Key('meta-rank'),
      onPressed: () => open(context, value, onChange),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      child: RankSpanLabel(value),
    ),
  );
}

/// 「全部段位」含未定级对局，首尾仅表示段位图谱两端，不附加查询参数。
class RankSpanLabel extends StatelessWidget {
  const RankSpanLabel(this.value, {this.prefix = '', super.key});
  final RankSpan value;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    final first = value.low;
    final last = value.high;
    PlayerRank rank(int badge) => PlayerRank(badge ~/ 10, badge % 10, null);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        RankIcon(
          first == null ? const PlayerRank(1, 0, null) : rank(first),
          key: const Key('rank-lower'),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            '$prefix${value.label}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (value.all || first != last) ...[
          const SizedBox(width: 6),
          RankIcon(
            last == null
                ? PlayerRank(PlayerRank.tiers.length - 1, 0, null)
                : rank(last),
            key: const Key('rank-upper'),
          ),
        ],
      ],
    );
  }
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

  @override
  Widget build(BuildContext context) => LumaDetailDialog(
    title: const Text('对局段位'),
    maxWidth: 600,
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
                avatar: RankIcon(PlayerRank(tier, 0, null)),
                showCheckmark: false,
                label: Text(PlayerRank.tiers[tier]),
                selected: _value.covers(tier),
                onSelected: (_) => _choose(RankSpan.tier(tier)),
              ),
          ],
        ),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          runSpacing: 4,
          spacing: 12,
          children: [
            Text('自选区间', style: context.type.titleSmall),
            Text(
              _value.label,
              style: context.type.titleSmall?.copyWith(
                color: context.colors.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        LumaRangePicker(
          key: const Key('rank-range'),
          count: PlayerRank.count,
          start: PlayerRank.indexOf(_low),
          end: PlayerRank.indexOf(_high),
          startLabel: '最低段位',
          endLabel: '最高段位',
          label: (index) => PlayerRank.badgeName(PlayerRank.badgeAt(index)),
          // 拖动时复用上方已有的大段徽章。应用后再请求准确的小段图标。
          icon: (index) =>
              RankIcon(PlayerRank(PlayerRank.badgeAt(index) ~/ 10, 0, null)),
          onChanged: (a, b) =>
              _choose(RankSpan(PlayerRank.badgeAt(a), PlayerRank.badgeAt(b))),
        ),
        Text('拖动两端选择范围。两端重合时只统计该小段。', style: context.type.bodySmall),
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
