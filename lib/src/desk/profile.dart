import 'dart:async';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/desk/player_header.dart';
import 'package:luma/src/desk/player_widgets.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

Future<void> linkAccount(
  BuildContext context, {
  int? candidate,
  bool detect = false,
}) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _LinkDialog(candidate: candidate, detect: detect),
  );
}

class _LinkDialog extends StatefulWidget {
  const _LinkDialog({required this.candidate, required this.detect});
  final int? candidate;
  final bool detect;
  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  late final _id = TextEditingController(
    text: widget.candidate?.toString() ?? '',
  );
  bool _busy = false;
  bool _automatic = false;
  String? _problem;
  @override
  void initState() {
    super.initState();
    if (widget.detect) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_detect());
      });
    }
  }

  @override
  void dispose() {
    _id.dispose();
    super.dispose();
  }

  Future<void> _detect() async {
    final desk = AtlasScope.of(context);
    setState(() {
      _busy = true;
      _problem = null;
    });
    final id = await desk.detectAccount();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _automatic = id != null;
      if (id == null) {
        _problem = '未识别到登录中的 Steam。请先在 Steam 登录，或手动填写好友代码。';
      } else {
        _id.text = PlayerId.steam64(id).toString();
      }
    });
  }

  Future<void> _confirm() async {
    final desk = AtlasScope.of(context);
    final id = PlayerId.parse(_id.text);
    if (id == null) {
      setState(() => _problem = '请输入有效的 Steam 数字 ID、好友代码或数字主页链接');
      return;
    }
    setState(() => _busy = true);
    final ok = await desk.change((lib) => lib.link(id));
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      notifyUser(context, '已关联到本机 · $id');
    } else {
      setState(() {
        _busy = false;
        _problem = '保存失败，请检查本地存储后重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final linked = AtlasScope.of(context).library.linkedAccount;
    final id = PlayerId.parse(_id.text);
    return AlertDialog(
      title: Text(linked == null ? '关联 Steam 账号' : '更换关联账号'),
      content: SizedBox(
        width: 450,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('仅在本机保存数字 ID。确认后会向 Deadlock API 查询这个玩家的公开战绩。'),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: _busy ? null : _detect,
                icon: const Icon(Icons.desktop_windows_outlined),
                label: const Text('识别本机 Steam'),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _id,
                enabled: !_busy,
                autofocus: !widget.detect,
                onChanged: (_) => setState(() {
                  _problem = null;
                  _automatic = false;
                }),
                decoration: InputDecoration(
                  labelText: 'Steam ID 或好友代码',
                  suffixIcon: IconButton(
                    tooltip: '如何找到 ID',
                    onPressed: () => steamHelp(context),
                    icon: const Icon(Icons.help_outline_rounded),
                  ),
                ),
              ),
              if (_problem != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _problem!,
                    style: TextStyle(color: context.colors.error),
                  ),
                ),
              if (id != null) ...[
                const SizedBox(height: 16),
                Text(
                  _automatic ? '请核对本机 Steam 账号' : '请核对待关联账号',
                  style: context.type.titleSmall,
                ),
                const SizedBox(height: 6),
                SelectableText(
                  '好友代码   $id\nSteam ID    ${PlayerId.steam64(id)}',
                ),
                if (linked != null && linked != id)
                  Text('确认后将替换当前关联的 $linked。', style: context.type.bodySmall),
              ],
              if (_busy) const LinearProgressIndicator(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _busy ? null : _confirm,
          child: const Text('确认关联'),
        ),
      ],
    );
  }
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  bool _all = false;
  bool _expanded = false;
  Future<void> _remove() async {
    final desk = AtlasScope.of(context);
    if (!await ask(
      context,
      '解除本机关联？',
      '之后不再自动查询该玩家。已保存的出装不会被删除，战绩缓存可在设置中清理。',
      '解除关联',
    )) {
      return;
    }
    final ok = await desk.change((lib) => lib.link(null));
    if (mounted) notifyUser(context, ok ? '已解除关联' : '未能保存更改');
  }

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final account = desk.library.linkedAccount;
    final gap = SizedBox(height: context.luma.gap);
    return ReadingPage(
      children: [
        PageHead(
          '我的角色',
          trailing: account == null
              ? null
              : IconButton(
                  tooltip: '更新我的战绩',
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: () => desk.refreshPlayer(account),
                ),
        ),
        if (account == null) ...[
          LumaPanel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                Image.asset(
                  'assets/brand/skyline.jpg',
                  height: 172,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  alignment: Alignment.topRight,
                ),
                Padding(
                  padding: const EdgeInsets.all(30),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('关联你的 Steam 账号', style: context.type.headlineSmall),
                      const SizedBox(height: 10),
                      const Text('打开应用就能看到最近胜率、个人段位和常用英雄。查询其他玩家不会切换你的角色。'),
                      const SizedBox(height: 24),
                      Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          FilledButton.icon(
                            onPressed: () => linkAccount(context, detect: true),
                            icon: const Icon(Icons.desktop_windows_rounded),
                            label: const Text('识别本机 Steam'),
                          ),
                          OutlinedButton(
                            onPressed: () => linkAccount(context),
                            child: const Text('手动填写 ID'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Text(
                        '只读取当前登录账号的数字 ID，确认后保存在这台电脑上。无需输入密码。',
                        style: context.type.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ] else ...[
          LumaPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PlayerHeader(account, refresh: desk.versionOf(account)),
                const SizedBox(height: 12),
                SelectableText('Steam ID    ${PlayerId.steam64(account)}'),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () => desk.viewPlayer(account),
                      icon: const Icon(Icons.history_rounded),
                      label: const Text('查看我的战绩'),
                    ),
                    TextButton(
                      onPressed: () => linkAccount(context),
                      child: const Text('更换账号'),
                    ),
                    TextButton(onPressed: _remove, child: const Text('解除关联')),
                  ],
                ),
              ],
            ),
          ),
          gap,
          QueryView<MatchHistory>(
            query: desk.api.history(account),
            refreshKey: desk.versionOf(account),
            builder: (context, snapshot, _) {
              final history = snapshot.value;
              if (history.recent.isEmpty) {
                return const LumaPanel(
                  child: LumaStatus.empty(
                    title: '暂无公开战绩',
                    message: '这里会显示已收录的最近对局。',
                  ),
                );
              }
              final ordered = _all ? history.allHeroes : history.recentHeroes;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LumaPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FormStrip(history, account: account),
                        gap,
                        SyncLine(snapshot),
                      ],
                    ),
                  ),
                  gap,
                  LumaPanel(
                    title: '常用英雄',
                    trailing: DropdownButton<bool>(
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
                      onChanged: (v) => setState(() {
                        _all = v ?? false;
                        _expanded = false;
                      }),
                    ),
                    child: Column(
                      children: [
                        LumaGroup(
                          children: [
                            for (final entry in ordered.take(
                              _expanded ? ordered.length : 6,
                            ))
                              _HeroForm(entry.key, entry.value),
                          ],
                        ),
                        if (ordered.length > 6)
                          TextButton(
                            onPressed: () =>
                                setState(() => _expanded = !_expanded),
                            child: Text(
                              _expanded ? '收起' : '查看全部 ${ordered.length} 位英雄',
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}

class _HeroForm extends StatelessWidget {
  const _HeroForm(this.id, this.history);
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
            onPressed: () => desk.showBuilds(id),
            icon: const Icon(Icons.layers_outlined),
          ),
        ],
      ),
    );
  }
}
