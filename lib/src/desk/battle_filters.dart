import 'package:flutter/services.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

typedef BattleSelection = ({int? hero, MatchKind? mode});
const BattleSelection noFilters = (hero: null, mode: null);

class BattleFilters extends StatelessWidget {
  const BattleFilters({
    required this.history,
    required this.value,
    required this.onChanged,
    super.key,
  });
  final MatchHistory history;
  final BattleSelection value;
  final ValueChanged<BattleSelection> onChanged;

  @override
  Widget build(BuildContext context) {
    final hero = value.hero;
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        HeroChoice(
          key: const Key('filter-hero'),
          value: hero,
          ids: history.allHeroes.map((entry) => entry.key).toList(),
          includeAll: true,
          onChanged: (id) => onChanged((hero: id, mode: value.mode)),
        ),
        LumaSelect<MatchKind?>(
          key: const Key('filter-mode'),
          value: value.mode,
          options: const [
            null,
            MatchKind.ranked,
            MatchKind.casual,
            MatchKind.brawl,
          ],
          label: (kind) => kind?.label ?? '全部模式',
          onChanged: (kind) => onChanged((hero: hero, mode: kind)),
          accent: value.mode != null,
        ),
        if (value != noFilters)
          TextButton.icon(
            onPressed: () => onChanged(noFilters),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            icon: const Icon(Icons.restart_alt_rounded, size: 17),
            label: const Text('重置'),
          ),
      ],
    );
  }
}

class BattlePager extends StatelessWidget {
  const BattlePager({
    required this.page,
    required this.onPage,
    required this.onSize,
    super.key,
  });
  final BattlePage page;
  final ValueChanged<int> onPage;
  final ValueChanged<int> onSize;

  @override
  Widget build(BuildContext context) => LumaResponsive(
    select: (width) =>
        (full: width >= 770, count: width >= 500, sizes: width >= 380),
    builder: (layout) {
      final current = page.number;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            if (layout.count) ...[
              Text('共 ${page.total} 场', style: context.type.bodySmall),
              const SizedBox(width: 14),
            ],
            if (layout.sizes)
              LumaSelect<int>(
                key: const Key('filter-size'),
                value: page.size,
                options: const [10, 20, 50],
                width: 126,
                label: (size) => '$size 场 / 页',
                onChanged: onSize,
              ),
            const Spacer(),
            IconButton(
              tooltip: '上一页',
              onPressed: current > 1 ? () => onPage(current - 1) : null,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            if (layout.full)
              for (final n in page.links)
                if (n == 0)
                  const SizedBox(width: 24, child: Center(child: Text('…')))
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Semantics(
                      selected: n == current,
                      label: '第 $n 页',
                      child: Material(
                        color: n == current
                            ? context.luma.selection
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                        child: InkWell(
                          key: Key('page-$n'),
                          onTap: () => onPage(n),
                          borderRadius: BorderRadius.circular(9),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: 34,
                              minHeight: 34,
                            ),
                            child: Center(
                              child: Text(
                                '$n',
                                style: context.type.labelLarge?.copyWith(
                                  color: n == current
                                      ? context.colors.primary
                                      : context.colors.onSurfaceVariant,
                                  fontWeight: n == current
                                      ? FontWeight.bold
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
            IconButton(
              tooltip: '下一页',
              onPressed: current < page.count
                  ? () => onPage(current + 1)
                  : null,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
            const SizedBox(width: 6),
            _PageJump(page: page, onPage: onPage),
          ],
        ),
      );
    },
  );
}

/// 只有提交时才翻页，输入多位数时不预取中间页。
class _PageJump extends StatefulWidget {
  const _PageJump({required this.page, required this.onPage});
  final BattlePage page;
  final ValueChanged<int> onPage;

  @override
  State<_PageJump> createState() => _PageJumpState();
}

class _PageJumpState extends State<_PageJump> {
  late final _input = TextEditingController(text: '${widget.page.number}');
  final _focus = FocusNode();

  @override
  void didUpdateWidget(_PageJump oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.page != oldWidget.page) _reset();
  }

  void _reset() {
    _input.text = '${widget.page.number}';
  }

  void _submit() {
    final n = int.tryParse(_input.text);
    _focus.unfocus();
    if (n == null) return _reset();
    final target = n.clamp(1, widget.page.count);
    if (target == widget.page.number) return _reset();
    widget.onPage(target);
  }

  @override
  void dispose() {
    _focus.dispose();
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.page.count;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: '输入页码，按回车跳转（1–$count）',
          child: SizedBox(
            width: count >= 1000 ? 70 : 54,
            height: 36,
            child: TextField(
              key: const Key('page-input'),
              controller: _input,
              focusNode: _focus,
              textAlign: TextAlign.center,
              textAlignVertical: TextAlignVertical.center,
              selectAllOnFocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(7),
              ],
              onSubmitted: (_) => _submit(),
              style: context.type.labelLarge,
              decoration: const InputDecoration(
                hintText: '页码',
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 3,
                  vertical: 8,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text('/ $count', style: context.type.labelLarge),
        IconButton(
          key: const Key('page-go'),
          tooltip: '跳转到指定页',
          onPressed: _submit,
          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
        ),
      ],
    );
  }
}
