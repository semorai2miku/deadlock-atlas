/// 地图和赛后轨迹共用世界坐标。屏幕坐标的纵轴只在投影时翻转。
typedef FieldPoint = ({double x, double y});
typedef Objective = ({int team, int id});
typedef Respawn = ({int first, int interval});

enum FieldLayer { camps, contests, defenses, shops, travel, supplies }

enum SiteKind {
  weak(FieldLayer.camps),
  medium(FieldLayer.camps),
  strong(FieldLayer.camps),
  vault(FieldLayer.camps),
  boss(FieldLayer.contests),
  bridge(FieldLayer.contests),
  urn(FieldLayer.contests),
  delivery(FieldLayer.contests),
  rift(FieldLayer.contests),
  core(FieldLayer.defenses),
  titan(FieldLayer.defenses),
  guardian(FieldLayer.defenses),
  walker(FieldLayer.defenses),
  sentry(FieldLayer.defenses),
  shop(FieldLayer.shops),
  portal(FieldLayer.travel),
  jump(FieldLayer.travel),
  rope(FieldLayer.travel),
  vent(FieldLayer.travel),
  veil(FieldLayer.travel),
  crate(FieldLayer.supplies),
  reinforced(FieldLayer.supplies),
  statue(FieldLayer.supplies),
  health(FieldLayer.supplies),
  bell(FieldLayer.supplies);

  const SiteKind(this.layer);
  final FieldLayer layer;

  bool get respawnsOnClear => switch (this) {
    weak ||
    medium ||
    strong ||
    vault ||
    boss ||
    crate ||
    reinforced ||
    statue ||
    health => true,
    _ => false,
  };
}

enum Lane { yellow, blue, green }

final class FieldSite {
  const FieldSite(
    this.kind,
    this.position, {
    this.height,
    this.exit,
    this.objective,
  });
  final SiteKind kind;
  final FieldPoint position;
  final int? height;
  final FieldPoint? exit;
  final Objective? objective;
}

final class FieldMap {
  FieldMap._(this.radius, this.lanes, this.sites, this.timers);

  final int radius;
  final Map<Lane, List<FieldPoint>> lanes;
  final List<FieldSite> sites;
  final Map<SiteKind, Respawn> timers;

  /// 新版图层与资料包一起校验，避免异常尺寸、重复建筑或零周期影响绘制。
  factory FieldMap.parse(Object? value) {
    if (value
        case {
          'radius': final int radius,
          'lanes': final Map<String, dynamic> lanes,
          'sites': final Map<String, dynamic> groups,
          'timers': final Map<String, dynamic> timers,
        }
        when radius >= 1000 && radius <= 30000) {
      FieldPoint point(int x, int y) {
        if (x.abs() > radius * 1.1 || y.abs() > radius * 1.1) {
          throw const FormatException('Map coordinates');
        }
        return (x: x.toDouble(), y: y.toDouble());
      }

      final routes = <Lane, List<FieldPoint>>{};
      for (final lane in Lane.values) {
        final path = lanes[lane.name];
        if (path is! List<Object?> || path.length < 2 || path.length > 512) {
          throw const FormatException('Map lane');
        }
        routes[lane] = [
          for (final pair in path)
            switch (pair) {
              [final int x, final int y] => point(x, y),
              _ => throw const FormatException('Lane coordinates'),
            },
        ];
      }
      final sites = <FieldSite>[];
      final objectives = <Objective>{};
      for (final kind in SiteKind.values) {
        final group = groups[kind.name];
        if (group is! List<Object?> || sites.length + group.length > 3200) {
          throw const FormatException('Map layer');
        }
        for (final entry in group) {
          switch ((kind, entry)) {
            case (
              SiteKind.portal || SiteKind.jump,
              [
                final int x,
                final int y,
                final int z,
                final int tx,
                final int ty,
              ],
            ):
              sites.add(
                FieldSite(kind, point(x, y), height: z, exit: point(tx, ty)),
              );
            case (
                  SiteKind.core ||
                      SiteKind.titan ||
                      SiteKind.guardian ||
                      SiteKind.walker,
                  [final int x, final int y, final int team, final int id],
                )
                when (team == 0 || team == 1) && id >= 0 && id <= 32:
              final objective = (team: team, id: id);
              if (!objectives.add(objective)) {
                throw const FormatException('Duplicate objective');
              }
              sites.add(FieldSite(kind, point(x, y), objective: objective));
            case (SiteKind.boss, [final int x, final int y]):
              sites.add(FieldSite(kind, point(x, y)));
            case (
              SiteKind.portal ||
                  SiteKind.jump ||
                  SiteKind.core ||
                  SiteKind.titan ||
                  SiteKind.guardian ||
                  SiteKind.walker ||
                  SiteKind.boss,
              _,
            ):
              throw const FormatException('Invalid map feature');
            case (_, [final int x, final int y, final int z])
                when z.abs() < 32000:
              sites.add(FieldSite(kind, point(x, y), height: z));
            default:
              throw const FormatException('Invalid map point');
          }
        }
      }
      final respawns = <SiteKind, Respawn>{};
      for (final kind in SiteKind.values) {
        if (!kind.respawnsOnClear &&
            !const {
              SiteKind.bridge,
              SiteKind.urn,
              SiteKind.rift,
            }.contains(kind)) {
          continue;
        }
        if (timers[kind.name] case [final int first, final int interval]
            when first >= 0 &&
                first <= 7200 &&
                interval > 0 &&
                interval <= 7200) {
          respawns[kind] = (first: first, interval: interval);
        } else {
          throw const FormatException('Invalid map time');
        }
      }
      if (sites.isEmpty) throw const FormatException('Empty map');
      return FieldMap._(radius, routes, sites, respawns);
    }
    throw const FormatException('Map data');
  }
}
