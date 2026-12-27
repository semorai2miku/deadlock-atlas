import 'package:luma/luma_ui.dart';
import 'package:luma/src/desk/item_visuals.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

/// 左栏讲效果和数值，右栏补充机制。两个区域共用一个滚动面，不截获滚轮。
class WikiColumns extends StatelessWidget {
  const WikiColumns({required this.main, this.aside, super.key});
  final Widget main;
  final Widget? aside;

  @override
  Widget build(BuildContext context) {
    final rail = aside;
    if (rail == null) return main;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth < 682 * scale) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              main,
              Divider(height: 32, color: context.luma.line),
              rail,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 62, child: main),
            const SizedBox(width: 22),
            Expanded(
              flex: 38,
              child: Container(
                decoration: BoxDecoration(
                  border: Border(left: BorderSide(color: context.luma.line)),
                ),
                padding: const EdgeInsets.only(left: 22),
                child: rail,
              ),
            ),
          ],
        );
      },
    );
  }
}

class WikiNotes extends StatelessWidget {
  const WikiNotes({
    this.notes = const [],
    this.tags = const [],
    this.extra,
    super.key,
  });
  final List<String> notes;
  final List<String> tags;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final ink = context.colors.primary;
    Widget heading(String label, IconData icon) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(icon, size: 17, color: ink),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              label,
              style: context.type.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (notes.isNotEmpty) ...[
          heading(context.l10n.mechanics, Icons.notes_rounded),
          for (final (i, note) in notes.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.only(
                      top: MediaQuery.textScalerOf(context).scale(9),
                      right: 10,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: ink,
                      ),
                      child: const SizedBox.square(dimension: 5),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      note,
                      style: context.type.bodyMedium?.copyWith(height: 1.65),
                    ),
                  ),
                ],
              ),
            ),
        ],
        if (tags.isNotEmpty) ...[
          if (notes.isNotEmpty) const SizedBox(height: 20),
          heading(context.l10n.targets, Icons.filter_center_focus_rounded),
          WikiTags(tags),
        ],
        if (extra != null) ...[
          if (notes.isNotEmpty || tags.isNotEmpty) const SizedBox(height: 16),
          extra!,
        ],
      ],
    );
  }
}

class WikiTags extends StatelessWidget {
  const WikiTags(this.tags, {super.key});
  final List<String> tags;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final text in tags)
        DecoratedBox(
          decoration: BoxDecoration(
            color: context.luma.inset,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 9),
            child: Text(
              text,
              style: context.type.labelMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
    ],
  );
}

/// 原文保持可选中和可读，只用颜色与粗细标记战斗术语。
class WikiEffectText extends StatelessWidget {
  const WikiEffectText(this.text, {super.key});
  final String text;
  static const _tones = {
    '近战重击伤害': '武器',
    '近战伤害': '武器',
    '武器伤害': '武器',
    '子弹伤害': '武器',
    '射速': '武器',
    '元灵伤害': '元灵',
    '元灵力量': '元灵',
    '元灵抗性': '元灵',
    '治疗': '活力',
    '生命恢复': '活力',
    '战斗屏障': '活力',
    '吸取生命': '活力',
    '击飞': '',
    '定身': '',
    '击退': '',
    '缴械': '',
    '沉默': '',
    '眩晕': '',
    '减速': '',
    '拖拽': '',
  };
  static const _englishTones = {
    'heavy melee damage': '武器',
    'melee damage': '武器',
    'weapon damage': '武器',
    'bullet damage': '武器',
    'fire rate': '武器',
    'spirit damage': '元灵',
    'spirit power': '元灵',
    'spirit resist': '元灵',
    'healing': '活力',
    'health regen': '活力',
    'barrier': '活力',
    'lifesteal': '活力',
    'knockup': '',
    'immobilize': '',
    'knockback': '',
    'disarm': '',
    'silence': '',
    'stun': '',
    'slow': '',
    'pull': '',
  };
  static final _terms = RegExp(
    [
      _tones.keys.join('|'),
      r'\b(?:' + _englishTones.keys.join('|') + r')\b',
    ].join('|'),
    caseSensitive: false,
  );

  @override
  Widget build(BuildContext context) {
    final spans = <InlineSpan>[];
    var start = 0;
    for (final match in _terms.allMatches(text)) {
      if (match.start > start) {
        spans.add(TextSpan(text: text.substring(start, match.start)));
      }
      final term = match[0]!;
      spans.add(
        TextSpan(
          text: term,
          style: TextStyle(
            color: itemTone(
              context,
              _tones[term] ?? _englishTones[term.toLowerCase()]!,
            ),
            fontWeight: FontWeight.w700,
          ),
        ),
      );
      start = match.end;
    }
    if (start < text.length) spans.add(TextSpan(text: text.substring(start)));
    return Text.rich(
      TextSpan(children: spans),
      style: context.type.bodyLarge?.copyWith(height: 1.62),
    );
  }
}
