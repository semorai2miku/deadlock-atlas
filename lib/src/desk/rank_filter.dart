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
  late final _draft = ValueNotifier(widget.initial);
  final _icons = [
    for (var i = 0; i < PlayerRank.tiers.length; i++)
      RankIcon(PlayerRank(i, 0, null)),
  ];

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  // 每个快捷选项只在选中状态发生变化时替换芯片，拖动不重建徽章和弹窗。
  Widget _shortcut(RankSpan range, {int? tier}) {
    final label = Text(range.label);
    ChoiceChip chip(bool selected) => ChoiceChip(
      key: tier == null ? null : ValueKey('rank-tier-$tier'),
      avatar: tier == null ? null : _icons[tier],
      showCheckmark: false,
      label: label,
      selected: selected,
      onSelected: (_) => _draft.value = range,
    );
    final selected = chip(true);
    final idle = chip(false);
    return ValueListenableBuilder(
      valueListenable: _draft,
      builder: (_, current, _) =>
          current.low == range.low && current.high == range.high
          ? selected
          : idle,
    );
  }

  Widget _selection(BuildContext context, RankSpan span, Widget? _) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('自选区间', style: context.type.titleSmall),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                span.label,
                style: context.type.titleSmall?.copyWith(
                  color: context.colors.primary,
                ),
                maxLines: 1,
                textAlign: TextAlign.end,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        LumaRangePicker(
          key: const Key('rank-range'),
          count: PlayerRank.count,
          start: span.low == null ? 0 : PlayerRank.indexOf(span.low!),
          end: span.high == null
              ? PlayerRank.count - 1
              : PlayerRank.indexOf(span.high!),
          startLabel: '最低段位',
          endLabel: '最高段位',
          label: (index) => PlayerRank.badgeName(PlayerRank.badgeAt(index)),
          icon: (index) => _icons[PlayerRank.badgeAt(index) ~/ 10],
          onChanged: (a, b) => _draft.value = RankSpan(
            PlayerRank.badgeAt(a),
            PlayerRank.badgeAt(b),
          ),
        ),
      ],
    );
  }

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
            _shortcut(const RankSpan.all()),
            _shortcut(RankSpan(91, 116)),
            _shortcut(RankSpan(101, 116)),
          ],
        ),
        const Divider(height: 28),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (var tier = 1; tier < PlayerRank.tiers.length; tier++)
              _shortcut(RankSpan.tier(tier), tier: tier),
          ],
        ),
        const SizedBox(height: 18),
        RepaintBoundary(
          child: ValueListenableBuilder(
            valueListenable: _draft,
            builder: _selection,
          ),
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
        onPressed: () => Navigator.pop(context, _draft.value),
        child: const Text('应用'),
      ),
    ],
  );
}
