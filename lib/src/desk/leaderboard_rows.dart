import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/battle_log.dart';
import 'package:luma/src/atlas/leaderboard.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/deadlock/query.dart';
import 'package:luma/src/desk/leaderboard_table.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

/// 昵称、服务器和战绩互不依赖。每批都按账号对齐，缺一批也能点击玩家。
typedef _Batch<T> = ({Map<int, T> values, bool loading, bool failed});

class LadderRows extends StatelessWidget {
  const LadderRows(
    this.entries,
    this.filter,
    this.columns, {
    required this.needle,
    required this.collecting,
    required this.revision,
    super.key,
  });
  final List<LadderEntry> entries;
  final LadderFilter filter;
  final LadderColumns columns;
  final String needle;
  final bool collecting;
  final int revision;

  Widget _read<T>(Query<Map<int, T>> query, Widget Function(_Batch<T>) show) =>
      QueryView<Map<int, T>>(
        query: query,
        refreshKey: revision,
        fallback: (_, error, _) => show((
          values: <int, T>{},
          loading: error == null,
          failed: error != null,
        )),
        builder: (_, snapshot, _) => show((
          values: snapshot.value,
          loading: snapshot.refreshing,
          failed: snapshot.failure != null,
        )),
      );

  @override
  Widget build(BuildContext context) {
    final api = AtlasScope.read(context).api;
    final ids = entries.map((e) => e.account);
    // 扫描期间仅补首屏资料，凑齐后统一查询整页，避免每批都重查相同玩家。
    if (collecting && entries.length < LadderFilter.limit) {
      const locations = (
        values: <int, LadderRegion>{},
        loading: false,
        failed: false,
      );
      const forms = (values: <int, LadderForm>{}, loading: true, failed: false);
      if (entries.length < 10) {
        return _list(
          context,
          const (values: <int, PublicProfile>{}, loading: true, failed: false),
          locations,
          forms,
        );
      }
      return _read(
        api.ladderProfiles(ids.take(10)),
        (profiles) => _list(context, profiles, locations, forms),
      );
    }
    Widget details(_Batch<LadderRegion> locations) => _read(
      api.ladderProfiles(ids),
      (profiles) => _read(
        api.ladderForms(ids, filter.period),
        (forms) => _list(context, profiles, locations, forms),
      ),
    );
    if (filter.region != null) {
      return details(const (
        values: <int, LadderRegion>{},
        loading: false,
        failed: false,
      ));
    }
    return _read(api.ladderRegions(ids), details);
  }

  Widget _list(
    BuildContext context,
    _Batch<PublicProfile> profiles,
    _Batch<LadderRegion> regions,
    _Batch<LadderForm> forms,
  ) {
    final account = PlayerId.parse(needle);
    final visible = entries.where((entry) {
      final id = entry.account;
      if (needle.isEmpty || id == account) return true;
      return profiles.values[id]?.name.toLowerCase().contains(needle) ?? false;
    }).toList();
    final missing = [
      if (profiles.failed) context.l10n.profileData,
      if (regions.failed) context.l10n.region,
      if (forms.failed) context.l10n.results,
    ];
    final loading = profiles.loading || regions.loading || forms.loading;
    return SliverMainAxisGroup(
      slivers: [
        if (missing.isNotEmpty || loading)
          SliverToBoxAdapter(
            child: missing.isEmpty
                ? const LinearProgressIndicator(minHeight: 2)
                : Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 8,
                      horizontal: 16,
                    ),
                    child: Text(
                      context.l10n.rankingSyncError(
                        missing.join(context.isEnglish ? ', ' : '、'),
                      ),
                      style: context.type.bodySmall,
                    ),
                  ),
          ),
        if (visible.isEmpty)
          SliverToBoxAdapter(
            child: Center(
              child: LumaStatus.empty(
                title: loading
                    ? context.l10n.findingPlayers
                    : context.l10n.noRankedPlayers,
              ),
            ),
          )
        else
          SliverList.builder(
            itemCount: visible.length,
            itemBuilder: (_, index) {
              final entry = visible[index];
              final id = entry.account;
              return LadderPlayerRow(
                key: ValueKey('ladder-player-$id'),
                columns: columns,
                entry: entry,
                hero: filter.hero,
                profile: profiles.values[id],
                region: regions.values[id],
                form: forms.values[id],
              );
            },
          ),
      ],
    );
  }
}
