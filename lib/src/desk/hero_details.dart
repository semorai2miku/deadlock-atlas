import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/desk/attribute_grid.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

class HeroDetails extends StatelessWidget {
  const HeroDetails(this.hero, {super.key});
  final HeroEntry hero;

  @override
  Widget build(BuildContext context) {
    final desk = AtlasScope.of(context);
    final gap = SizedBox(height: context.luma.gap);
    return PageRouteFrame(
      title: hero.name,
      action: FilledButton.icon(
        icon: const Icon(Icons.layers_outlined),
        label: const Text('查看出装'),
        onPressed: () {
          desk.showBuilds(hero.id);
          Navigator.of(context).popUntil((route) => route.isFirst);
        },
      ),
      body: ReadingPage(
        children: [
          LumaPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AtlasImage(
                      hero.card ?? hero.icon,
                      size: MediaQuery.sizeOf(context).width < 600 ? 64 : 122,
                      radius: 17,
                      label: hero.name,
                    ),
                    SizedBox(width: context.luma.gap),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hero.role.isEmpty ? hero.name : hero.role,
                            style: context.type.titleLarge,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            hero.description,
                            style: context.type.bodyLarge?.copyWith(
                              height: 1.6,
                            ),
                          ),
                          if (hero.complexity != null) ...[
                            const SizedBox(height: 9),
                            Text(
                              '操作难度  ${hero.complexity}',
                              style: context.type.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (hero.lore.isNotEmpty)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('角色故事'),
                    children: [
                      SelectableText(
                        hero.lore,
                        style: context.type.bodyLarge?.copyWith(height: 1.7),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          if (hero.stats.isNotEmpty) ...[
            gap,
            LumaPanel(title: '初始属性', child: AttributeGrid(hero.stats)),
          ],
          gap,
          QueryView<ItemCatalog>(
            query: desk.api.items(),
            builder: (context, data, _) {
              final catalog = data.value;
              final weapon = catalog.weapons[hero.weapon];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (data.failure != null) SyncLine(data),
                  if (weapon != null) ...[_Weapon(weapon), gap],
                  if (hero.growth.isNotEmpty) ...[
                    LumaPanel(
                      title: '每次标准升级',
                      child: AttributeGrid(hero.growth),
                    ),
                    gap,
                  ],
                  Text('英雄技能', style: context.type.titleLarge),
                  gap,
                  if (hero.skills.isEmpty)
                    const LumaPanel(child: Text('暂未收录技能资料')),
                  for (final (index, key) in hero.skills.indexed) ...[
                    if (catalog.byName[key] case final skill?)
                      _Skill(skill, index + 1)
                    else
                      LumaPanel(child: Text('技能 ${index + 1} 的资料暂不可用')),
                    gap,
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Weapon extends StatelessWidget {
  const _Weapon(this.stats);
  final WeaponStats stats;

  @override
  Widget build(BuildContext context) {
    String decimal(num number) =>
        number.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
    PropertyLine property(String title, String value) =>
        (label: title, value: value, detail: '');
    return LumaPanel(
      title: '主武器',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AttributeGrid([
            property('理论秒伤', stats.dps.toStringAsFixed(1)),
            property('单发子弹伤害', decimal(stats.damage)),
            property('每秒射击', decimal(stats.shotsPerSecond)),
            if (stats.ammo != null) property('弹匣容量', '${stats.ammo}'),
            if (stats.reload != null)
              property('换弹时间', '${decimal(stats.reload!)} 秒'),
            if (stats.burst > 1) property('每轮连发', '${stats.burst} 发'),
            if (stats.pellets > 1) property('每发弹丸', '${stats.pellets} 枚'),
            if (stats.speed != null)
              property('弹速', '${decimal(stats.speed!)} 米/秒'),
            if (stats.critical != null)
              property('近距暴击倍率', '${decimal(stats.critical!)}×'),
            if (stats.falloffStart != null && stats.falloffEnd != null)
              property(
                '伤害衰减距离',
                '${decimal(stats.falloffStart!)} – ${decimal(stats.falloffEnd!)} 米',
              ),
          ]),
          const SizedBox(height: 10),
          Text(
            '理论秒伤按近距离连续射击计算，计入连发间隔与弹丸数量，未计换弹、暴击、技能及装备效果。',
            style: context.type.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _Skill extends StatelessWidget {
  const _Skill(this.skill, this.number);
  final ItemEntry skill;
  final int number;
  @override
  Widget build(BuildContext context) => LumaPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AtlasImage(skill.image, label: skill.name, size: 54, radius: 12),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$number  ·  ${skill.name}',
                    style: context.type.titleMedium,
                  ),
                  for (final line in {skill.description, ...skill.effects})
                    if (line.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          line,
                          style: context.type.bodyMedium?.copyWith(
                            height: 1.65,
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
        if (skill.stats.isNotEmpty) ...[
          const SizedBox(height: 15),
          AttributeGrid(skill.stats),
        ],
        for (final (tier, bonuses) in skill.skillLevels.indexed)
          if (bonuses.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 72,
                  child: Text(
                    '${const [1, 2, 5][tier]} 点升级',
                    style: context.type.labelLarge?.copyWith(
                      color: context.colors.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    bonuses
                        .map((p) => '${p.label} ${p.value}'.trim())
                        .join('  ·  '),
                  ),
                ),
              ],
            ),
          ],
      ],
    ),
  );
}
