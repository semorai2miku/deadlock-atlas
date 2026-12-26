import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// 小段图标不可用时退回同段位徽章，离线且从未缓存时使用通用奖牌。
class RankIcon extends StatelessWidget {
  const RankIcon(this.rank, {this.size = 24, super.key});

  final PlayerRank rank;
  final double size;

  @override
  Widget build(BuildContext context) {
    final badge = DeadlockApi.rankIcon(rank);
    final tier = DeadlockApi.rankIcon(rank, tierOnly: true);
    final placeholder = Icon(Icons.military_tech_outlined, size: size * .8);
    Widget image(String? uri, Widget fallback) => AtlasImage(
      uri,
      size: size,
      radius: 0,
      fit: BoxFit.contain,
      loading: placeholder,
      fallback: fallback,
    );
    return image(badge, badge == tier ? placeholder : image(tier, placeholder));
  }
}
