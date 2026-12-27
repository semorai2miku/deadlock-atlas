import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/desk/game_labels.dart';
import 'package:luma/src/desk/rank_filter.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

String patchDate(PatchPeriod patch) =>
    dateText(patch.update.published, withYear: true).substring(5);

String periodLabel(BuildContext context, MetaQuery query) {
  final first = dateText(query.period.start);
  final end = query.period.end;
  final last = end == null
      ? context.l10n.untilNow
      : context.l10n.untilDate(dateText(end));
  return '${query.cachedVersions ? context.l10n.cachedPatchLead : ''}$first $last';
}

/// 只有先确定了补丁区间，才允许读取榜单。离线时明确标记本地版本表。
class VersionedStats extends StatelessWidget {
  const VersionedStats({required this.builder, super.key});
  final Widget Function(BuildContext, MetaQuery, List<PatchPeriod>) builder;

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final filters = desk.statistics;
    return ListenableBuilder(
      listenable: Listenable.merge([filters, desk.updates.versions]),
      builder: (context, _) {
        final book = desk.updates;
        final versions = book.versions.value;
        if (versions.isEmpty && book.officialError == null && book.checking) {
          return const Center(child: CircularProgressIndicator());
        }
        final selected = filters.patch == null
            ? versions.firstOrNull
            : versions
                  .where((v) => v.update.published == filters.patch)
                  .firstOrNull;
        if (selected == null) {
          return Center(
            child: SingleChildScrollView(
              child: LumaStatus.failure(
                title: versions.isEmpty
                    ? context.l10n.patchNotKnown
                    : context.l10n.patchOld,
                retry: versions.isEmpty
                    ? book.check
                    : () => filters.selectPatch(null),
              ),
            ),
          );
        }
        final query = MetaQuery(
          selected,
          ranks: filters.ranks,
          mode: filters.mode,
          cachedVersions: book.officialError != null,
        );
        if (!selected.started(DateTime.now())) {
          return Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(context.l10n.patchFrom(dateText(selected.start))),
                  const SizedBox(height: 8),
                  MetaControls(query, versions, compact: true),
                  TextButton(
                    onPressed: book.check,
                    child: Text(context.l10n.refreshPatches),
                  ),
                ],
              ),
            ),
          );
        }
        return builder(context, query, versions);
      },
    );
  }
}

class MetaControls extends StatelessWidget {
  const MetaControls(
    this.query,
    this.versions, {
    this.compact = false,
    super.key,
  });
  final MetaQuery query;
  final List<PatchPeriod> versions;
  final bool compact;

  Future<void> _version(BuildContext context) async {
    final filters = AtlasScope.read(context).statistics;
    final selected = await showDialog<PatchPeriod>(
      context: context,
      builder: (dialog) => LumaDetailDialog(
        title: Text(context.l10n.choosePatch),
        maxWidth: 510,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final version in versions)
              ListTile(
                key: ValueKey('patch-${version.minTimestamp}'),
                selected: query.period.minTimestamp == version.minTimestamp,
                selectedTileColor: dialog.luma.selection,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                title: Text(
                  '${version.current ? context.l10n.currentPatchLead : ''}${dateText(version.update.published, withYear: true)}',
                ),
                subtitle: Text(
                  version.update.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: query.period.minTimestamp == version.minTimestamp
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.pop(dialog, version),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(context.l10n.cancel),
          ),
        ],
      ),
    );
    if (context.mounted && selected != null) filters.selectPatch(selected);
  }

  @override
  Widget build(BuildContext context) {
    final filters = AtlasScope.read(context).statistics;
    final period = query.period;
    if (compact) {
      return PopupMenuButton<Object>(
        key: const Key('compact-statistics'),
        tooltip: context.l10n.filterPatchRank,
        icon: const Icon(Icons.tune_rounded),
        onSelected: (v) async {
          if (v == 'version') {
            await _version(context);
          } else if (v == 'rank') {
            await RankFilter.open(context, query.ranks, filters.selectRanks);
          } else if (v is MetaMode) {
            filters.selectMode(v);
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 'version',
            child: Text(context.l10n.patchDateLabel(patchDate(period))),
          ),
          PopupMenuItem(
            value: 'rank',
            child: RankSpanLabel(query.ranks, prefix: context.l10n.rankLead),
          ),
          const PopupMenuDivider(),
          for (final mode in MetaMode.values)
            CheckedPopupMenuItem(
              value: mode,
              checked: query.mode == mode,
              child: Text(context.l10n.statsMode(mode)),
            ),
        ],
      );
    }
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Tooltip(
          message: '${period.update.title}\n${periodLabel(context, query)}',
          child: OutlinedButton.icon(
            key: const Key('meta-version'),
            onPressed: () => _version(context),
            icon: const Icon(Icons.calendar_today_outlined, size: 16),
            label: Text(
              period.current
                  ? '${query.cachedVersions ? context.l10n.cachedPatch : context.l10n.currentPatch} · ${patchDate(period)}'
                  : context.l10n.patchOn(
                      dateText(period.update.published, withYear: true),
                    ),
            ),
          ),
        ),
        RankFilter(query.ranks, filters.selectRanks),
        LumaSelect<MetaMode>(
          key: const Key('meta-mode'),
          value: query.mode,
          width: 118,
          options: MetaMode.values,
          label: (mode) => context.l10n.statsMode(mode),
          onChanged: filters.selectMode,
        ),
      ],
    );
  }
}
