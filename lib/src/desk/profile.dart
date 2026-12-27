import 'dart:async';

import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/desk/battle_filters.dart';
import 'package:luma/src/desk/battle_history.dart';
import 'package:luma/src/desk/player_widgets.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

/// 复盘和排行榜沿用当前路由栈，返回时恢复来源页，独立于侧栏中的搜索结果。
void openPlayerHistory(
  BuildContext context,
  int account, {
  BattleSelection initialFilter = noFilters,
}) => pushPage(
  context,
  Builder(
    builder: (route) => PageRouteFrame(
      title: context.l10n.playerMatches,
      action: linkPlayerAction(route, account),
      body: BattleHistory(account, initialFilter: initialFilter),
    ),
  ),
);

Widget? linkPlayerAction(BuildContext context, int account) =>
    AtlasScope.of(context).library.linkedAccount == account
    ? null
    : IconButton(
        tooltip: context.l10n.linkThisPlayer,
        onPressed: () => linkAccount(context, candidate: account),
        icon: const Icon(Icons.link_rounded),
      );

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
    if (widget.detect && AtlasScope.read(context).detectAccount != null) {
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
    final id = await desk.detectAccount?.call();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _automatic = id != null;
      if (id == null) {
        _problem = context.l10n.steamNotFound;
      } else {
        _id.text = PlayerId.steam64(id).toString();
      }
    });
  }

  Future<void> _confirm() async {
    final desk = AtlasScope.of(context);
    final id = PlayerId.parse(_id.text);
    if (id == null) {
      setState(() => _problem = context.l10n.enterSteamId);
      return;
    }
    setState(() => _busy = true);
    final ok = await desk.change((lib) => lib.link(id));
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      notifyUser(context, context.l10n.linkedAccount(id));
    } else {
      setState(() {
        _busy = false;
        _problem = context.l10n.saveDeviceError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final linked = AtlasScope.of(context).library.linkedAccount;
    final id = PlayerId.parse(_id.text);
    return AlertDialog(
      title: Text(
        linked == null ? context.l10n.linkAccount : context.l10n.changeLink,
      ),
      content: SizedBox(
        width: 450,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.l10n.accountConsent),
              const SizedBox(height: 18),
              if (AtlasScope.read(context).detectAccount != null) ...[
                OutlinedButton.icon(
                  onPressed: _busy ? null : _detect,
                  icon: const Icon(Icons.desktop_windows_outlined),
                  label: Text(context.l10n.detectSteam),
                ),
                const SizedBox(height: 18),
              ],
              TextField(
                controller: _id,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                enabled: !_busy,
                autofocus: !widget.detect,
                onChanged: (_) => setState(() {
                  _problem = null;
                  _automatic = false;
                }),
                decoration: InputDecoration(
                  labelText: context.l10n.idOrCode,
                  suffixIcon: IconButton(
                    tooltip: context.l10n.findId,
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
                  _automatic
                      ? context.l10n.checkLocalAccount
                      : context.l10n.checkNewAccount,
                  style: context.type.titleSmall,
                ),
                const SizedBox(height: 6),
                SelectableText(
                  context.l10n.accountInfo(id, PlayerId.steam64(id)),
                ),
                if (linked != null && linked != id)
                  Text(
                    context.l10n.replaceAccount(linked),
                    style: context.type.bodySmall,
                  ),
              ],
              if (_busy) const LinearProgressIndicator(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: _busy ? null : _confirm,
          child: Text(context.l10n.confirmLink),
        ),
      ],
    );
  }
}

/// 固定读取本机关联账号，搜索其他玩家不会覆盖这里的页码或筛选。
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final account = AtlasScope.of(context).library.linkedAccount;
    if (account != null) {
      return BattleHistory(
        account,
        key: ValueKey(account),
        title: context.l10n.myMatches,
        accountAction: const _AccountMenu(),
        onChangeAccount: () => linkAccount(context),
      );
    }
    return ReadingPage(
      children: [
        PageHead(context.l10n.myProfile),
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
                    Text(
                      context.l10n.linkYourAccount,
                      style: context.type.headlineSmall,
                    ),
                    const SizedBox(height: 24),
                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        if (AtlasScope.read(context).detectAccount != null)
                          FilledButton.icon(
                            onPressed: () => linkAccount(context, detect: true),
                            icon: const Icon(Icons.desktop_windows_rounded),
                            label: Text(context.l10n.detectSteam),
                          ),
                        if (AtlasScope.read(context).detectAccount == null)
                          FilledButton.icon(
                            onPressed: () => linkAccount(context),
                            icon: const Icon(Icons.link_rounded),
                            label: Text(context.l10n.linkAccount),
                          )
                        else
                          OutlinedButton(
                            onPressed: () => linkAccount(context),
                            child: Text(context.l10n.typeId),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

enum _AccountAction { change, remove }

class _AccountMenu extends StatelessWidget {
  const _AccountMenu();

  Future<void> _remove(BuildContext context) async {
    final desk = AtlasScope.of(context);
    if (!await ask(
      context,
      context.l10n.unlinkQuestion,
      context.l10n.unlinkDescription,
      context.l10n.unlink,
    )) {
      return;
    }
    final ok = await desk.change((lib) => lib.link(null));
    if (context.mounted) {
      notifyUser(context, ok ? context.l10n.unlinked : context.l10n.cannotSave);
    }
  }

  @override
  Widget build(BuildContext context) => PopupMenuButton<_AccountAction>(
    tooltip: context.l10n.manageAccount,
    icon: const Icon(Icons.more_horiz_rounded),
    onSelected: (action) => switch (action) {
      _AccountAction.change => linkAccount(context),
      _AccountAction.remove => _remove(context),
    },
    itemBuilder: (_) => [
      PopupMenuItem(
        value: _AccountAction.change,
        child: Text(context.l10n.changeAccount),
      ),
      PopupMenuItem(
        value: _AccountAction.remove,
        child: Text(context.l10n.unlink),
      ),
    ],
  );
}
