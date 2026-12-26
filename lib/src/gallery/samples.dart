import 'dart:async';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/appearance/appearance.dart';
import 'package:material_ui/material_ui.dart';

/// 只负责演示组件的真实交互，不依赖外部服务。
class ActionSamples extends StatelessWidget {
  const ActionSamples({super.key});

  @override
  Widget build(BuildContext context) => LumaPanel(
    title: '按钮',
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Wrap(
        runAlignment: WrapAlignment.center,
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          LumaTaskButton(
            label: '异步操作',
            icon: Icons.play_arrow_rounded,
            task: () async {
              await Future<void>.delayed(const Duration(milliseconds: 850));
              if (context.mounted) showLumaNotice(context, '操作完成');
            },
            onError: (_, _) => showLumaNotice(context, '操作未完成'),
          ),
          OutlinedButton(
            onPressed: () => showLumaNotice(context, '点击了次要按钮'),
            child: const Text('次要按钮'),
          ),
          TextButton(
            onPressed: () => showLumaNotice(context, '点击了文字按钮'),
            child: const Text('文字按钮'),
          ),
        ],
      ),
    ),
  );
}

class AppearanceControls extends StatelessWidget {
  const AppearanceControls({
    required this.value,
    required this.onChange,
    super.key,
  });

  final Appearance value;
  final ValueChanged<Appearance> onChange;

  Future<void> _reset(BuildContext context) async {
    final confirmed = await confirmLumaAction(
      context,
      title: '恢复默认外观？',
      message: '主题色、明暗模式、布局和动效将恢复初始设置。',
      confirm: '恢复默认',
    );
    if (confirmed && context.mounted) onChange(const Appearance());
  }

  @override
  Widget build(BuildContext context) => LumaPanel(
    title: '界面选项',
    child: LumaGroup(
      children: [
        LumaSwitchTile(
          icon: Icons.view_agenda_outlined,
          title: '紧凑布局',
          value: value.compact,
          onChanged: (enabled) => onChange(value.copyWith(compact: enabled)),
        ),
        LumaSwitchTile(
          icon: Icons.motion_photos_on_outlined,
          title: '过渡动效',
          value: value.animate,
          onChanged: (enabled) => onChange(value.copyWith(animate: enabled)),
        ),
        LumaTile(
          icon: Icons.restore_rounded,
          title: '恢复默认外观',
          onTap: () => unawaited(_reset(context)),
        ),
      ],
    ),
  );
}

class FeedbackSamples extends StatelessWidget {
  const FeedbackSamples({super.key});

  Future<void> _confirm(BuildContext context) async {
    final ok = await confirmLumaAction(
      context,
      title: '确认操作',
      message: '确认后将显示一条完成提示。',
      confirm: '继续',
    );
    if (context.mounted && ok) showLumaNotice(context, '已确认');
  }

  Future<void> _choose(BuildContext context) async {
    const options = [
      (icon: Icons.check_circle_outline_rounded, label: '完成'),
      (icon: Icons.info_outline_rounded, label: '提示'),
      (icon: Icons.error_outline_rounded, label: '提醒'),
    ];
    final selected = await showLumaSheet<int>(
      context,
      title: '选择提示样式',
      builder: (overlay) => LumaGroup(
        children: [
          for (var i = 0; i < options.length; i++)
            LumaTile(
              icon: options[i].icon,
              title: options[i].label,
              onTap: () => Navigator.of(overlay).pop(i),
            ),
        ],
      ),
    );
    if (selected != null && context.mounted) {
      final choice = options[selected];
      showLumaNotice(context, '已选择「${choice.label}」', icon: choice.icon);
    }
  }

  @override
  Widget build(BuildContext context) => LumaPanel(
    title: '交互反馈',
    child: LumaGroup(
      children: [
        LumaTile(
          icon: Icons.chat_bubble_outline_rounded,
          title: '轻提示',
          onTap: () => showLumaNotice(context, '这是一条轻提示'),
        ),
        LumaTile(
          icon: Icons.web_asset_rounded,
          title: '确认对话框',
          onTap: () => unawaited(_confirm(context)),
        ),
        LumaTile(
          icon: Icons.vertical_align_bottom_rounded,
          title: '自适应面板',
          onTap: () => unawaited(_choose(context)),
        ),
      ],
    ),
  );
}
