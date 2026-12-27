import 'dart:convert';
import 'dart:io';

import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/atlas_storage/wiki_edition.dart';

/// Convert a reviewed pair of public data files to world coordinates.
/// No image URLs, HTML or executable expressions are part of the map.
void main(List<String> args) {
  if (args.length != 2) {
    throw ArgumentError(
      'dart run tool/wiki/map_data.dart <directory> <revision>',
    );
  }
  Object? source(String name) =>
      jsonDecode(File('${args[0]}/$name.json').readAsStringSync());
  final data = source('map') as WikiFields;
  final entities = data['entities'] as WikiFields;
  final radius = data['radius'] as int;
  final misc = (source('misc-entities') as List<Object?>).cast<WikiFields>();
  WikiFields rule(String name) =>
      misc.singleWhere((e) => e['class_name'] == name);

  final file = File('wiki/atlas.json');
  final document = jsonDecode(file.readAsStringSync()) as WikiFields;
  final revision = int.parse(args[1]);
  if (revision <= (document['revision'] as int)) {
    throw ArgumentError('Increase the WIKI revision');
  }
  final groups = {for (final kind in SiteKind.values) kind.name: <List<int>>[]};
  List<int> coordinates(Object? values) =>
      (values as List<Object?>).cast<num>().map((v) => v.round()).toList();

  for (final camp
      in (data['neutral_camps'] as List<Object?>).cast<WikiFields>()) {
    groups[camp['kind']]!.add(coordinates(camp['position']));
  }
  groups['boss']!.add([0, 0]);
  const category = {
    'crates': 'crate',
    'tough_crates': 'reinforced',
    'golden_statues': 'statue',
    'bells': 'bell',
    'healing_snacks': 'health',
    'bridge_buffs': 'bridge',
    'climb_ropes': 'rope',
    'teleporters': 'portal',
    'shops': 'shop',
    'soul_urn_spawns': 'urn',
    'soul_urn_pads': 'delivery',
    'base_sentries': 'sentry',
    'bounce_pads': 'jump',
    'steam_vents': 'vent',
    'cosmic_veils': 'veil',
    'unstable_rifts': 'rift',
  };
  for (final row in category.entries) {
    for (final entity
        in (entities[row.key] as List<Object?>).cast<WikiFields>()) {
      groups[row.value]!.add([
        ...coordinates(entity['position']),
        if (entity.containsKey('target') && entity['target'] != null)
          ...coordinates(entity['target']).take(2),
      ]);
    }
  }
  final objectives = data['objective_positions'] as WikiFields;
  for (final entry in objectives.entries) {
    final pos = entry.value as WikiFields;
    final tokens = entry.key.split('_');
    final team = int.parse(tokens[0].substring(4));
    final (kind, id) = switch (tokens[1]) {
      'core' => ('core', 0),
      'titan' => ('titan', 9),
      'tier1' => ('guardian', int.parse(tokens[2])),
      'tier2' => ('walker', 4 + int.parse(tokens[2])),
      _ => throw FormatException(entry.key),
    };
    // The source reports the top-left of each icon rectangle.
    final x = (pos['left_relative'] as num) + (kind == 'core' ? .15 : .05);
    final y = (pos['top_relative'] as num) + (kind == 'core' ? .04 : .05);
    groups[kind]!.add([
      ((x - .5) * 2 * radius).round(),
      ((.5 - y) * 2 * radius).round(),
      team,
      id,
    ]);
  }

  final lanes = <String, List<List<int>>>{};
  for (final p in (data['zipline_paths'] as List<Object?>).cast<WikiFields>()) {
    final origin = (p['origin'] as List<Object?>).cast<num>();
    final key = switch ((p['color'] as String).toLowerCase()) {
      '#f1cc30' => 'yellow',
      '#29b1cc' => 'blue',
      '#59b247' => 'green',
      _ => throw const FormatException('Unexpected lane color'),
    };
    lanes[key] = [
      for (final pair
          in (p['P0_points'] as List<Object?>).cast<List<Object?>>())
        [for (var i = 0; i < 2; i++) (origin[i] + (pair[i] as num)).round()],
    ];
  }
  final timers = <String, List<int>>{};
  for (final kind in ['weak', 'medium', 'strong', 'vault', 'boss']) {
    final group = switch (kind) {
      'vault' => 'vaults',
      'boss' => 'midboss',
      _ => kind,
    };
    final record = rule('neutral_camp_$group');
    timers[kind] = [
      record['initial_spawn_delay_in_seconds'] as int,
      record['spawn_interval_in_seconds'] as int,
    ];
  }
  for (final e in const {
    'crate': 'breakable_prop_wooden_crate',
    'reinforced': 'breakable_prop_tough_crate',
    'statue': 'breakable_item_container',
    'health': 'pickup_floating_health',
    'bridge': 'item_powerup_spawner',
  }.entries) {
    final record = rule('citadel_${e.value}');
    timers[e.key] = [
      (record['initial_spawn_time'] as num?)?.round() ?? 0,
      ((record['respawn_time'] ?? record['spawn_interval']) as num).round(),
    ];
  }
  timers['urn'] = [600, 300];
  timers['rift'] = [660, 420];

  final map = {
    'radius': radius,
    'lanes': lanes,
    'sites': groups,
    'timers': timers,
  };
  final layout = FieldMap.parse(map);
  document['revision'] = revision;
  (document['catalog'] as WikiFields)['map'] = map;
  final text = '${const JsonEncoder.withIndent('  ').convert(document)}\n';
  WikiEdition.parse(text);
  file.writeAsStringSync(text);
  stdout.writeln(
    'WIKI $revision · ${layout.sites.length} sites · ${layout.lanes.length} lanes',
  );
}
