import 'package:flutter/services.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class PageButton extends StatelessWidget {
  const PageButton({
    required this.tooltip,
    required this.onPressed,
    required this.icon,
    super.key,
  });

  final String tooltip;
  final VoidCallback? onPressed;
  final Icon icon;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 36,
    child: IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      icon: icon,
    ),
  );
}

/// 只有提交时才翻页，输入多位数时不预取中间页。
class PageJump extends StatefulWidget {
  const PageJump({
    required this.number,
    required this.onPage,
    this.count,
    this.id = 'page',
    super.key,
  });
  final int number;

  /// 远端榜单没有总页数，只有已知总数的本地战绩需要限幅。
  final int? count;
  final String id;
  final ValueChanged<int> onPage;

  @override
  State<PageJump> createState() => _PageJumpState();
}

class _PageJumpState extends State<PageJump> {
  late final _input = TextEditingController(text: '${widget.number}');
  final _focus = FocusNode();

  @override
  void didUpdateWidget(PageJump oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.number != oldWidget.number || widget.count != oldWidget.count) {
      _reset();
    }
  }

  void _reset() {
    _input.text = '${widget.number}';
  }

  void _submit() {
    final n = int.tryParse(_input.text);
    _focus.unfocus();
    if (n == null) return _reset();
    final target = n.clamp(1, widget.count ?? 9999999);
    if (target == widget.number) return _reset();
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
    final count = widget.count;
    final shape = OutlineInputBorder(
      borderRadius: BorderRadius.circular(9),
      borderSide: BorderSide(
        color: context.colors.outline.withValues(alpha: .55),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: count == null
              ? context.l10n.pageInput
              : context.l10n.pageRange(count),
          child: SizedBox(
            width: count == null || count >= 1000 ? 70 : 54,
            height: 36,
            child: TextField(
              key: Key('${widget.id}-input'),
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
              decoration: InputDecoration(
                hintText: context.l10n.pageNumber,
                isDense: true,
                enabledBorder: shape,
                focusedBorder: shape.copyWith(
                  borderSide: BorderSide(
                    color: context.colors.primary,
                    width: 1.6,
                  ),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 3,
                  vertical: 10,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          count == null ? context.l10n.page : '/ $count',
          style: context.type.labelLarge,
        ),
        PageButton(
          key: Key('${widget.id}-go'),
          tooltip: context.l10n.goToPage,
          onPressed: _submit,
          icon: Icon(
            count == null
                ? Icons.keyboard_return_rounded
                : Icons.arrow_forward_rounded,
            size: 18,
          ),
        ),
      ],
    );
  }
}
