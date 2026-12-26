import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/atlas/updates.dart';
import 'package:luma/src/desk/rank_filter.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

String patchDate(PatchPeriod patch) =>
    dateText(patch.update.published, withYear: true).substring(5);

String periodLabel(MetaQuery query) {
  final first = dateText(query.period.start);
  final end = query.period.end;
  final last = end == null ? '至今' : '至 ${dateText(end)}';
  return '${query.cachedVersions ? '缓存版本 · ' : ''}$first $last';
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
      listenable: filters,
      builder: (context, _) => QueryView<List<GameUpdate>>(
        query: desk.api.updates(chinese: false),
        refreshKey: filters.revision,
        builder: (context, snapshot, refresh) {
          final versions = PatchPeriod.from(snapshot.value);
          final selected = filters.patch == null
              ? versions.firstOrNull
              : versions
                    .where((v) => v.update.published == filters.patch)
                    .firstOrNull;
          if (selected == null) {
            return Center(
              child: SingleChildScrollView(
                child: LumaStatus.failure(
                  title: versions.isEmpty ? '暂时无法确定版本' : '该版本已不在近期更新列表中',
                  message: '为避免合并不同版本的对局，暂不展示统计。',
                  retry: versions.isEmpty
                      ? refresh
                      : () => filters.selectPatch(null),
                ),
              ),
            );
          }
          final query = MetaQuery(
            selected,
            ranks: filters.ranks,
            mode: filters.mode,
            cachedVersions: snapshot.failure != null,
          );
          if (!selected.started(DateTime.now())) {
            return Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('新版样本正在积累，${dateText(selected.start)} 后开始统计。'),
                    const SizedBox(height: 8),
                    MetaControls(query, versions, compact: true),
                    TextButton(onPressed: refresh, child: const Text('刷新版本')),
                  ],
                ),
              ),
            );
          }
          return builder(context, query, versions);
        },
      ),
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
        title: const Text('选择游戏版本'),
        maxWidth: 510,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '按官方更新公告分期。比赛按开局时间归属，舍去补丁交界处不足一小时的部分。时间均为本地时间。',
              style: dialog.type.bodySmall,
            ),
            const SizedBox(height: 10),
            for (final version in versions)
              ListTile(
                key: ValueKey('patch-${version.minTimestamp}'),
                selected: query.period.minTimestamp == version.minTimestamp,
                selectedTileColor: dialog.luma.selection,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                title: Text(
                  '${version.current ? '当前版本  ·  ' : ''}${dateText(version.update.published, withYear: true)}',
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
            child: const Text('取消'),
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
        tooltip: '筛选版本与段位',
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
            child: Text('游戏版本  ·  ${patchDate(period)}'),
          ),
          PopupMenuItem(
            value: 'rank',
            child: Text('段位  ·  ${query.ranks.label}'),
          ),
          const PopupMenuDivider(),
          for (final mode in MetaMode.values)
            CheckedPopupMenuItem(
              value: mode,
              checked: query.mode == mode,
              child: Text(mode.label),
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
          message: '${period.update.title}\n${periodLabel(query)}',
          child: OutlinedButton.icon(
            key: const Key('meta-version'),
            onPressed: () => _version(context),
            icon: const Icon(Icons.calendar_today_outlined, size: 16),
            label: Text(
              period.current
                  ? '${query.cachedVersions ? '缓存版本' : '当前版本'} · ${patchDate(period)}'
                  : '${dateText(period.update.published, withYear: true)} 版本',
            ),
          ),
        ),
        RankFilter(query.ranks, filters.selectRanks),
        DropdownButton<MetaMode>(
          key: const Key('meta-mode'),
          value: query.mode,
          isDense: true,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          borderRadius: BorderRadius.circular(12),
          underline: const SizedBox.shrink(),
          items: [
            for (final mode in MetaMode.values)
              DropdownMenuItem(
                value: mode,
                child: Text(mode.label, style: context.type.bodyMedium),
              ),
          ],
          onChanged: (value) {
            if (value != null) filters.selectMode(value);
          },
        ),
      ],
    );
  }
}
