import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/desk/lesson/calculations.dart';
import 'package:luma/src/desk/lesson/diagram.dart';
import 'package:luma/src/desk/lesson/elements.dart';
import 'package:luma/src/desk/lesson/heroes.dart';
import 'package:luma/src/desk/lesson/shop.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class WikiLesson extends StatelessWidget {
  const WikiLesson(this.topic, {super.key});
  final WikiTopic topic;

  @override
  Widget build(BuildContext context) {
    final id = topic.id;
    return switch (id) {
      'weapons' ||
      'skills' ||
      'boons' ||
      'shop' ||
      'brawl' => QueryView<ItemCatalog>(
        query: AtlasScope.read(context).api.items(),
        pauseWhenHidden: true,
        fallback: (_, _, _) => const SizedBox.shrink(),
        builder: (context, result, _) => switch (id) {
          'weapons' ||
          'boons' => HeroComparison(result.value, growth: id == 'boons'),
          'skills' => UpgradeTrial(result.value),
          _ => EquipmentExample(result.value, enhanced: id == 'brawl'),
        },
      ),
      'resists' ||
      'spirit' ||
      'healing' ||
      'control' ||
      'souls' ||
      'ranked' => Calculation(id),
      'lanes' ||
      'defenses' ||
      'patron' ||
      'transit' ||
      'camps' ||
      'pickups' ||
      'urn' ||
      'rift' ||
      'midboss' => MapDiagram(id),
      'melee' || 'movement' || 'orbs' || 'signals' || 'death' => _Shortcuts(id),
      _ => const SizedBox.shrink(),
    };
  }
}

class _Shortcuts extends StatelessWidget {
  const _Shortcuts(this.id);
  final String id;

  @override
  Widget build(BuildContext context) {
    final t = context.l10n;
    final c = context.colors;
    final type = context.type;
    final rows = switch (id) {
      'melee' => [
        (Icons.sports_mma_outlined, t.wikiLightAttack, '${t.wikiKeyTap}  Q'),
        (Icons.front_hand_outlined, t.wikiHeavyAttack, '${t.wikiKeyHold}  Q'),
        (Icons.shield_outlined, t.wikiParry, 'F'),
      ],
      'movement' => [
        (Icons.directions_run_rounded, t.wikiDash, 'Shift'),
        (Icons.keyboard_double_arrow_up, t.wikiJump, 'Space'),
        (Icons.north_east_rounded, t.wikiAirDash, 'Space  →  Shift'),
      ],
      'signals' => [
        (Icons.chat_bubble_outline_rounded, t.wikiTeamChat, 'Enter'),
        (Icons.forum_outlined, t.wikiAllChat, 'Shift + Enter'),
      ],
      'orbs' => [
        (Icons.circle, t.wikiGreenOrb, t.wikiConfirmOrb),
        (Icons.circle, t.wikiOrangeOrb, t.wikiDenyOrb),
        (Icons.sports_mma_rounded, t.wikiMeleeAttack, t.wikiMeleeOrb),
      ],
      _ => [
        (Icons.timer_outlined, t.wikiRespawnNormal, t.wikiRespawnBase),
        (Icons.diamond_outlined, t.wikiRespawnCrystal, t.wikiRespawnHere),
      ],
    };
    return ExamplePanel(
      title: const {'signals', 'movement', 'melee'}.contains(id)
          ? t.wikiMoves
          : null,
      children: [
        for (final (i, row) in rows.indexed) ...[
          if (i > 0) Divider(height: 20, color: c.outlineVariant),
          Row(
            children: [
              Icon(
                row.$1,
                size: 19,
                color: id == 'orbs' && i < 2
                    ? (i == 0 ? Colors.green : Colors.orange)
                    : c.primary,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(row.$2, style: type.bodyMedium)),
              const SizedBox(width: 8),
              Flexible(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: c.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(9),
                      border: Border(
                        bottom: BorderSide(width: 2, color: c.outlineVariant),
                      ),
                    ),
                    child: Text(
                      row.$3,
                      style: type.labelLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

IconData topicIcon(String id) => switch (id) {
  'weapons' => Icons.my_location_outlined,
  'melee' => Icons.sports_mma_outlined,
  'spirit' => Icons.auto_awesome_outlined,
  'resists' => Icons.shield_outlined,
  'healing' => Icons.favorite_border_rounded,
  'control' => Icons.timer_outlined,
  'movement' => Icons.directions_run_rounded,
  'skills' => Icons.electric_bolt_outlined,
  'lanes' => Icons.route_outlined,
  'defenses' => Icons.fort_outlined,
  'patron' => Icons.castle_outlined,
  'transit' => Icons.alt_route_rounded,
  'camps' => Icons.park_outlined,
  'pickups' => Icons.inventory_2_outlined,
  'urn' => Icons.local_shipping_outlined,
  'rift' => Icons.blur_circular_outlined,
  'midboss' => Icons.diamond_outlined,
  'souls' => Icons.toll_rounded,
  'orbs' => Icons.bubble_chart_outlined,
  'boons' => Icons.trending_up_rounded,
  'shop' => Icons.storefront_outlined,
  'death' => Icons.restart_alt_rounded,
  'ranked' => Icons.emoji_events_outlined,
  'brawl' => Icons.sports_kabaddi_outlined,
  'signals' => Icons.campaign_outlined,
  _ => Icons.menu_book_outlined,
};
