import 'dart:async';

import 'package:luma/foundation.dart';
import 'package:luma/src/atlas/build_advice.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/atlas/statistics.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/deadlock/query.dart';

/// 不同统计源可以分别命中本地缓存。空列表是有效的零样本，null 表示尚未取得数据。
typedef BuildData = ({
  HeroSample? hero,
  List<EquipmentSample>? items,
  List<SkillPath>? paths,
  Map<int, Results>? firstMaxed,
});

/// 分批交付。某一项超时不清掉其他分区，切换英雄或筛选条件时一起取消旧订阅。
final class BuildQuery implements QuerySource<BuildData> {
  const BuildQuery(this.api, this.hero, this.filter);
  final DeadlockApi api;
  final int hero;
  final MetaQuery filter;

  @override
  Object get identity => (api, hero, filter.key);

  @override
  Stream<Snapshot<BuildData>> open({bool force = false}) {
    final output = StreamController<Snapshot<BuildData>>();
    final subscriptions = <StreamSubscription<Object?>>[];
    HeroSample? summary;
    List<EquipmentSample>? purchases;
    List<SkillPath>? paths;
    Map<int, Results>? priority;
    final checked = <Object, DateTime>{};
    ResourceFailure? failure;
    var remaining = 0;

    void emit() {
      if (output.isClosed || !output.hasListener) return;
      final done = remaining == 0;
      if (checked.isNotEmpty) {
        output.add(
          Snapshot(
            (
              hero: summary,
              items: purchases,
              paths: paths,
              firstMaxed: priority,
            ),
            checked.values.reduce((a, b) => a.isBefore(b) ? a : b),
            refreshing: !done,
            failure: failure,
          ),
        );
      } else if (done) {
        output.addError(
          failure ?? const ResourceFailure(FailureKind.unavailable),
        );
      }
      if (done) unawaited(output.close());
    }

    void subscribe<T>(Query<T> query, void Function(T) accept) {
      remaining++;
      subscriptions.add(
        query
            .open(force: force)
            .listen(
              (snapshot) {
                accept(snapshot.value);
                checked[query.identity] = snapshot.checkedAt;
                failure ??= snapshot.failure;
                // 每份查询在最后一帧之后立即结束，由 onDone 发布完成状态。
                if (snapshot.refreshing) emit();
              },
              onError: (Object error) {
                failure ??= error is ResourceFailure
                    ? error
                    : const ResourceFailure(FailureKind.invalid);
              },
              onDone: () {
                remaining--;
                emit();
              },
            ),
      );
    }

    output.onListen = () {
      subscribe(api.heroStats(filter), (rows) {
        summary = rows.where((row) => row.hero == hero).firstOrNull;
      });
      subscribe(api.equipmentStats(hero, filter), (rows) => purchases = rows);
      subscribe(api.skillPaths(hero, filter), (rows) => paths = rows);
      subscribe(api.firstMaxed(hero, filter), (rows) => priority = rows);
    };
    output.onCancel = () async {
      await Future.wait([for (final sub in subscriptions) sub.cancel()]);
    };
    return output.stream;
  }
}
