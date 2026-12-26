import 'package:luma/src/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

/// 共享的分组容器，只在需要标题或统一留白时使用。
class LumaPanel extends StatelessWidget {
  const LumaPanel({
    required this.child,
    this.title,
    this.trailing,
    this.padding,
    super.key,
  });

  final Widget child;
  final String? title;
  final Widget? trailing;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final tokens = context.luma;
    return Material(
      color: tokens.panel,
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(tokens.radius),
        side: BorderSide(color: tokens.line.withValues(alpha: .58)),
      ),
      clipBehavior: Clip.antiAlias,
      child: ScrollbarTheme(
        data: ScrollbarTheme.of(context)
            .copyWith(mainAxisMargin: tokens.radius),
        child: Padding(
          padding: padding ?? EdgeInsets.all(tokens.padding),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null || trailing != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          title ?? '',
                          style: context.type.titleMedium,
                        ),
                      ),
                    ),
                    ?trailing,
                  ],
                ),
                SizedBox(height: tokens.gap),
              ],
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// 成组的同类条目。分隔线从正文左侧开始，不切穿图标。
class LumaGroup extends StatelessWidget {
  const LumaGroup({required this.children, this.indent = 58, super.key});
  final List<Widget> children;
  final double indent;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < children.length; i++) ...[
        if (i != 0) Divider(indent: indent),
        children[i],
      ],
    ],
  );
}

/// 为包含自适应表格、图形的详情提供有限宽度，避免预估子树的固有尺寸。
class LumaDetailDialog extends StatelessWidget {
  const LumaDetailDialog({
    required this.title,
    required this.content,
    required this.actions,
    this.maxWidth = 660,
    super.key,
  });
  final Widget title;
  final Widget content;
  final List<Widget> actions;
  final double maxWidth;
  @override
  Widget build(BuildContext context) {
    final gap = MediaQuery.sizeOf(context).width < 560 ? 14.0 : 24.0;
    return Dialog(
      insetPadding: EdgeInsets.all(gap),
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(gap, gap, gap, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DefaultTextStyle.merge(
                    style: context.type.titleLarge,
                    child: title,
                  ),
                  SizedBox(height: gap),
                  content,
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(gap, 4, gap, 12),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              children: actions,
            ),
          ),
        ],
      ),
    );
  }
}

class LumaTile extends StatelessWidget {
  const LumaTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.color,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final accent = color ?? context.colors.primary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 4,
          vertical: context.luma.gap * .68,
        ),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: accent.withValues(alpha: .11),
                borderRadius: BorderRadius.circular(13),
              ),
              child: SizedBox.square(
                dimension: 40,
                child: Icon(icon, color: accent, size: 21),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: context.type.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(subtitle!, style: context.type.bodySmall),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (trailing != null)
              trailing!
            else if (onTap != null)
              Icon(Icons.chevron_right_rounded, color: context.colors.outline),
          ],
        ),
      ),
    );
  }
}

/// 整行与开关共用同一个值，并向读屏软件提供一个可切换项。
class LumaSwitchTile extends StatelessWidget {
  const LumaSwitchTile({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: LumaTile(
      icon: icon,
      title: title,
      subtitle: subtitle,
      onTap: () => onChanged(!value),
      trailing: Switch(value: value, onChanged: onChanged),
    ),
  );
}

/// 根据父容器宽度切列，避免把手机、分屏和桌面窗口写成三套逻辑。
class LumaColumns extends StatelessWidget {
  const LumaColumns({
    required this.first,
    required this.second,
    this.minimumWidth = 340,
    super.key,
  });

  final Widget first;
  final Widget second;
  final double minimumWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limits) {
      final gap = context.luma.gap;
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final double minColumn = minimumWidth * scale.clamp(1.0, 1.4);
      final width = limits.maxWidth;
      final columnWidth = width >= minColumn * 2 + gap
          ? (width - gap) / 2
          : width;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          SizedBox(width: columnWidth, child: first),
          SizedBox(width: columnWidth, child: second),
        ],
      );
    },
  );
}
