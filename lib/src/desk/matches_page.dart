import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/reports.dart';
import 'package:luma/src/desk/battle_history.dart';
import 'package:luma/src/desk/game_labels.dart';
import 'package:luma/src/desk/mouse_back.dart';
import 'package:luma/src/desk/player_widgets.dart';
import 'package:luma/src/desk/profile.dart';
import 'package:luma/src/desk/report_page.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class MatchesPage extends StatelessWidget {
  const MatchesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AtlasScope.of(context);
    final account = state.current;
    return account == null
        ? LumaResponsive(
            select: (width) => width < 630,
            builder: (compact) => _SearchPage(compact: compact),
          )
        : MouseBack(
            onBack: state.openSearch,
            child: BattleHistory(
              account,
              key: ValueKey(account),
              title: context.l10n.playerMatches,
              onBack: state.openSearch,
              onViewed: state.remember,
              accountAction: linkPlayerAction(context, account),
            ),
          );
  }
}

class _SearchPage extends StatefulWidget {
  const _SearchPage({required this.compact});
  final bool compact;
  @override
  State<_SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<_SearchPage> {
  final _text = TextEditingController();
  bool _match = false;
  String? _error;
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final state = AtlasScope.of(context);
    final id = _match ? parseMatchId(_text.text) : PlayerId.parse(_text.text);
    if (id == null) {
      final name = _text.text.trim();
      if (_match ||
          name.isEmpty ||
          name.runes.length > 64 ||
          name.contains('://') ||
          RegExp(r'^\d+$').hasMatch(name) ||
          name.startsWith('[U:')) {
        setState(
          () => _error = _match
              ? context.l10n.enterMatchNumber
              : context.l10n.enterPlayerDetails,
        );
        return;
      }
      setState(() => _error = null);
      final selected = await showDialog<int>(
        context: context,
        builder: (_) => _NameResults(name),
      );
      if (mounted && selected != null) state.viewPlayer(selected);
      return;
    }
    setState(() => _error = null);
    if (_match) {
      openReport(context, id);
    } else {
      state.viewPlayer(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AtlasScope.of(context);
    final mine = state.library.linkedAccount;
    final recent = state.library.recent;
    final gap = context.luma.gap;
    final compact = widget.compact;
    return ReadingPage(
      children: [
        PageHead(
          context.l10n.matchSearch,
          trailing: mine == null
              ? TextButton.icon(
                  onPressed: () => state.select(Section.profile),
                  icon: const Icon(Icons.person_add_alt_rounded, size: 19),
                  label: Text(context.l10n.linkSteam),
                )
              : TextButton.icon(
                  onPressed: () => state.select(Section.profile),
                  icon: const Icon(Icons.person_outline_rounded),
                  label: Text(context.l10n.myMatches),
                ),
        ),
        ClipRSuperellipse(
          borderRadius: BorderRadius.circular(context.luma.radius + 3),
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  'assets/brand/skyline.jpg',
                  fit: BoxFit.cover,
                  alignment: Alignment.topRight,
                  excludeFromSemantics: true,
                  color: compact ? const Color(0x66031328) : null,
                  colorBlendMode: BlendMode.darken,
                ),
              ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color(0x9E061C36),
                        Color(0x3D061C36),
                        Colors.transparent,
                      ],
                      stops: [.0, .58, 1.0],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.all(compact ? 22 : 36),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _match ? context.l10n.findMatch : context.l10n.findPlayer,
                      style: context.type.headlineMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 26),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 540),
                      child: Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(15),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: const Key('lookup'),
                                  controller: _text,
                                  focusNode: state.queryFocus,
                                  onSubmitted: (_) => _submit(),
                                  style: const TextStyle(
                                    color: Color(0xFF142C48),
                                    fontSize: 15,
                                  ),
                                  cursorColor: const Color(0xFF1455B5),
                                  onChanged: (_) {
                                    if (_error != null) {
                                      setState(() => _error = null);
                                    }
                                  },
                                  decoration: InputDecoration(
                                    filled: false,
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 14,
                                    ),
                                    prefixIcon: const Icon(
                                      Icons.search_rounded,
                                      color: Color(0xFF5B6D83),
                                      size: 22,
                                    ),
                                    border: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    hintText: _match
                                        ? context.l10n.matchHint
                                        : compact
                                        ? context.l10n.playerHint
                                        : context.l10n.playerSearchHint,
                                    hintStyle: const TextStyle(
                                      color: Color(0xFF60728A),
                                      fontSize: 14,
                                    ),
                                  ),
                                ),
                              ),
                              FilledButton(
                                onPressed: _submit,
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(70, 46),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  backgroundColor: const Color(0xFF1764CF),
                                  foregroundColor: Colors.white,
                                ),
                                child: Text(context.l10n.lookUp),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: Color(0xFFFFCDCD)),
                        ),
                      ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 14,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TextButton.icon(
                          onPressed: () {
                            setState(() {
                              _match = !_match;
                              _text.clear();
                              _error = null;
                            });
                            state.queryFocus.requestFocus();
                          },
                          icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                          ),
                          label: Text(
                            _match
                                ? context.l10n.switchToPlayer
                                : context.l10n.searchByMatchId,
                          ),
                        ),
                        if (!_match)
                          TextButton.icon(
                            onPressed: () => steamHelp(context),
                            icon: const Icon(
                              Icons.help_outline_rounded,
                              size: 16,
                            ),
                            style: TextButton.styleFrom(
                              foregroundColor: const Color(0xFFC7DDF8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                            ),
                            label: Text(context.l10n.whereIsId),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (recent.isNotEmpty) ...[
          SizedBox(height: gap),
          Wrap(
            spacing: 9,
            runSpacing: 5,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(context.l10n.recentSearches, style: context.type.titleSmall),
              for (final id in recent)
                InputChip(
                  label: Text('$id'),
                  onPressed: () => state.viewPlayer(id),
                  deleteButtonTooltipMessage: context.l10n.removeSearch,
                  onDeleted: () async {
                    final ok = await state.change((lib) => lib.forget(id));
                    if (!ok && context.mounted) {
                      notifyUser(context, context.l10n.searchRemoveError);
                    }
                  },
                ),
            ],
          ),
        ],
        SizedBox(height: gap + 6),
        QueryView<List<MatchReport>>(
          query: state.api.latest(),
          builder: (context, data, reload) => LumaPanel(
            title: context.l10n.latestPublicMatches,
            trailing: IconButton(
              onPressed: data.refreshing ? null : reload,
              tooltip: context.l10n.refreshPublicMatches,
              icon: const Icon(Icons.refresh_rounded, size: 21),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (data.value.isEmpty)
                  LumaStatus.empty(title: context.l10n.emptyPublicMatches)
                else
                  LumaGroup(
                    indent: 0,
                    children: [for (final m in data.value) PublicMatchTile(m)],
                  ),
                if (data.refreshing || data.failure != null) ...[
                  const SizedBox(height: 10),
                  SyncLine(data),
                ],
              ],
            ),
          ),
          fallback: (context, error, reload) => LumaPanel(
            title: context.l10n.latestPublicMatches,
            child: error == null
                ? const LinearProgressIndicator()
                : LumaStatus.failure(
                    title: messageFor(context, error),
                    retry: reload,
                  ),
          ),
        ),
      ],
    );
  }
}

class PublicMatchTile extends StatelessWidget {
  const PublicMatchTile(this.report, {super.key});
  final MatchReport report;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final wide = bounds.maxWidth >= 720;
      final small = bounds.maxWidth < 470;
      final size = wide ? 32.0 : 24.0;
      Widget team(int side) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final member in report.team(side).take(6))
            Padding(
              padding: EdgeInsets.symmetric(horizontal: wide ? 2.5 : 1.5),
              child: HeroIcon(member.hero, size: size),
            ),
        ],
      );
      final score = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          team(0),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: wide ? 16 : 8),
            child: Text(
              '${report.kills(0) ?? '—'}  :  ${report.kills(1) ?? '—'}',
              style: context.type.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          team(1),
        ],
      );
      return InkWell(
        onTap: () => openReport(context, report.id),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
          child: Row(
            children: [
              if (!wide)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '#${report.id}  ·  ${context.l10n.matchMode(report.kind)}  ·  ${durationText(report.seconds)}',
                        style: context.type.titleSmall,
                      ),
                      if (small)
                        Text(
                          dateText(report.time),
                          style: context.type.bodySmall,
                        )
                      else ...[
                        const SizedBox(height: 8),
                        FittedBox(fit: BoxFit.scaleDown, child: score),
                      ],
                    ],
                  ),
                )
              else ...[
                SizedBox(
                  width: 126,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('#${report.id}', style: context.type.titleSmall),
                      Text(
                        dateText(report.time),
                        style: context.type.bodySmall,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: FittedBox(fit: BoxFit.scaleDown, child: score),
                ),
                SizedBox(
                  width: 102,
                  child: Text(
                    '${context.l10n.matchMode(report.kind)}  ${durationText(report.seconds)}',
                    textAlign: TextAlign.end,
                    style: context.type.bodySmall,
                  ),
                ),
              ],
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, color: context.colors.outline),
            ],
          ),
        ),
      );
    },
  );
}

class _NameResults extends StatelessWidget {
  const _NameResults(this.name);
  final String name;
  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.read(context);
    return AlertDialog(
      title: Text(
        context.l10n.searchTitle(name),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      content: SizedBox(
        width: 475,
        height: 420,
        child: QueryView<Map<int, PublicProfile>>(
          query: desk.api.searchPlayers(name),
          builder: (context, data, _) {
            final results = data.value.entries.toList();
            if (results.isEmpty) {
              return LumaStatus.empty(title: context.l10n.noPlayers);
            }
            return ListView.builder(
              itemCount: results.length,
              itemBuilder: (context, i) {
                final result = results[i];
                final title = result.value.name.isEmpty
                    ? context.l10n.playerNumber(result.key)
                    : result.value.name;
                return ListTile(
                  key: ValueKey('candidate-${result.key}'),
                  contentPadding: EdgeInsets.zero,
                  leading: AtlasImage(
                    result.value.avatar,
                    label: title,
                    size: 42,
                  ),
                  title: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(context.l10n.friendCode(result.key)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).pop(result.key),
                );
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.cancel),
        ),
      ],
    );
  }
}
