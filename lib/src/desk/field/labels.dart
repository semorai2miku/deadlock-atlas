import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/atlas/field_plan.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

extension FieldLabels on AtlasStrings {
  String layer(FieldLayer value) => switch (value) {
    FieldLayer.camps => fieldCamps,
    FieldLayer.contests => fieldContests,
    FieldLayer.defenses => fieldDefenses,
    FieldLayer.shops => fieldShops,
    FieldLayer.travel => fieldTravel,
    FieldLayer.supplies => fieldSupplies,
  };
  String site(SiteKind value) => switch (value) {
    SiteKind.weak => fieldWeak,
    SiteKind.medium => fieldMedium,
    SiteKind.strong => fieldStrong,
    SiteKind.vault => fieldVault,
    SiteKind.boss => fieldBoss,
    SiteKind.bridge => fieldBridge,
    SiteKind.urn => fieldUrn,
    SiteKind.delivery => fieldDelivery,
    SiteKind.rift => fieldRift,
    SiteKind.core => fieldCore,
    SiteKind.titan => fieldTitan,
    SiteKind.guardian => fieldGuardian,
    SiteKind.walker => fieldWalker,
    SiteKind.sentry => fieldSentry,
    SiteKind.shop => fieldShop,
    SiteKind.portal => fieldPortal,
    SiteKind.jump => fieldJump,
    SiteKind.rope => fieldRope,
    SiteKind.vent => fieldVent,
    SiteKind.veil => fieldVeil,
    SiteKind.crate => fieldCrate,
    SiteKind.reinforced => fieldReinforced,
    SiteKind.statue => fieldStatue,
    SiteKind.health => fieldHealth,
    SiteKind.bell => fieldBell,
  };
  String planTool(PlanTool value) => switch (value) {
    PlanTool.position => fieldPosition,
    PlanTool.route => fieldRoute,
    PlanTool.mark => fieldMark,
    PlanTool.vision => fieldVision,
    PlanTool.pan => fieldPan,
  };
}

const fieldBlue = Color(0xff73bdff);
const fieldAmber = Color(0xffffaf67);
Color fieldTeam(int team) => team == 0 ? fieldBlue : fieldAmber;

Color laneColor(Lane lane) => switch (lane) {
  Lane.yellow => const Color(0xffffd36e),
  Lane.blue => const Color(0xff53d6f7),
  Lane.green => const Color(0xff8ade91),
};
Color siteColor(SiteKind kind) => switch (kind) {
  SiteKind.weak => const Color(0xff8fe8b4),
  SiteKind.medium => const Color(0xfffbd36d),
  SiteKind.strong => const Color(0xffff836e),
  SiteKind.vault => const Color(0xffd89ff7),
  SiteKind.boss => const Color(0xffffc568),
  SiteKind.portal || SiteKind.rift => const Color(0xffd4a3ff),
  SiteKind.bridge => const Color(0xff8af4ed),
  SiteKind.shop || SiteKind.health => const Color(0xff67e5b6),
  SiteKind.urn ||
  SiteKind.delivery ||
  SiteKind.statue => const Color(0xffffde85),
  SiteKind.crate || SiteKind.reinforced => const Color(0xffecc69c),
  _ => const Color(0xffa4d8ff),
};

IconData layerIcon(FieldLayer layer) => switch (layer) {
  FieldLayer.camps => Icons.park_outlined,
  FieldLayer.contests => Icons.diamond_outlined,
  FieldLayer.defenses => Icons.shield_outlined,
  FieldLayer.shops => Icons.storefront_rounded,
  FieldLayer.travel => Icons.alt_route_rounded,
  FieldLayer.supplies => Icons.inventory_2_outlined,
};

IconData planIcon(PlanTool tool) => switch (tool) {
  PlanTool.position => Icons.person_pin_circle_outlined,
  PlanTool.route => Icons.gesture_rounded,
  PlanTool.mark => Icons.flag_outlined,
  PlanTool.vision => Icons.visibility_outlined,
  PlanTool.pan => Icons.open_with_rounded,
};
