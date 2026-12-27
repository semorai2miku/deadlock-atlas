import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/leaderboard.dart';
import 'package:luma/src/atlas/matches.dart';
import 'package:luma/src/atlas/meta.dart';
import 'package:luma/src/l10n/strings.dart';

/// Stable game identifiers are mapped to display text at the view boundary.
extension GameLabels on AtlasStrings {
  String regionName(LadderRegion value) => switch (value) {
    LadderRegion.asia => asia,
    LadderRegion.europe => europe,
    LadderRegion.northAmerica => northAmerica,
    LadderRegion.southAmerica => southAmerica,
    LadderRegion.oceania => oceania,
    LadderRegion.africa => africa,
    LadderRegion.other => other,
  };

  String seasonName(LadderPeriod period) {
    final number = RegExp(r'^(?:测试赛季|Test Season)\s*(\d+.*)$')
        .firstMatch(period.label)?[1];
    return number == null ? period.label : testSeason(number);
  }

  String itemKind(ItemKind value) => switch (value) {
    ItemKind.standard => standardItems,
    ItemKind.legendary => legendaryItems,
    ItemKind.holiday => christmasItems,
    ItemKind.corrupted => corruptedItems,
    ItemKind.enhanced => enhancedItems,
  };

  String categoryName(String category) => switch (category) {
    '武器' => weapon,
    '元灵' => spirit,
    '活力' => vitality,
    '全部' => all,
    _ => category,
  };

  String matchMode(MatchKind kind) => switch (kind) {
    MatchKind.ranked => ranked,
    MatchKind.casual => casual,
    MatchKind.brawl => brawl,
    MatchKind.custom => customGame,
    MatchKind.bots => bots,
    MatchKind.other => other,
  };

  String statsMode(MetaMode mode) => switch (mode) {
    MetaMode.normal => standard,
    MetaMode.ranked => ranked,
    MetaMode.casual => casual,
  };

  String outcome(Outcome value) => switch (value) {
    Outcome.win => victory,
    Outcome.loss => defeat,
    Outcome.unscored => unscored,
    Outcome.unknown => unknownOutcome,
  };

  String tierName(int tier) => switch (tier) {
    <= 0 => rankNone,
    1 => initiate,
    2 => seeker,
    3 => alchemist,
    4 => arcanist,
    5 => ritualist,
    6 => emissary,
    7 => archon,
    8 => oracle,
    9 => phantom,
    10 => ascendant,
    11 => eternus,
    _ => rankNumber(tier),
  };

  String rankName(PlayerRank rank) {
    final tier = tierName(rank.tier);
    if (rank.badge == null) return tier;
    return '$tier ${PlayerRank.division(rank.subrank)}';
  }

  String badgeName(int badge) =>
      rankName(PlayerRank(badge ~/ 10, badge % 10, null));

  String rankSpan(RankSpan span) {
    if (span.all) return allRanks;
    final from = span.low!, to = span.high!;
    if (from == to) return badgeName(from);
    if (span.covers(from ~/ 10)) return tierName(from ~/ 10);
    if (to == 116 && from % 10 == 1) return atLeastRank(tierName(from ~/ 10));
    if (from % 10 == 1 && to % 10 == 6) {
      return '${tierName(from ~/ 10)} – ${tierName(to ~/ 10)}';
    }
    return '${badgeName(from)} – ${badgeName(to)}';
  }
}
