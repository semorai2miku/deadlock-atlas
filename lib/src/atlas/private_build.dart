import 'dart:convert';

import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/l10n/language.dart';

enum DraftIssue {
  noAccount,
  noCache,
  running,
  changed,
  accountChanged,
  unsupported,
  access,
  duplicate,
  full,
  tooLarge,
  unavailableItems,
  invalidSkills,
  empty,
  invalidName,
}

final class DraftFailure implements Exception {
  const DraftFailure(this.issue);
  final DraftIssue issue;
}

/// Only transferable fields cross this boundary. Player notes, public build
/// identifiers, and local primary keys are never sent to Steam's directory.
final class PrivateBuild {
  const PrivateBuild._(
    this.hero,
    this.name,
    this.groups,
    this.steps,
    this.language,
  );

  final int hero;
  final String name;
  final List<GuideSection> groups;
  final List<GuideStep> steps;
  final AppLanguage language;
  int get itemCount =>
      groups.fold(0, (count, group) => count + group.items.length);

  static const maxNameBytes = 48;
  static const maxGroupItems = 24;
  static const maxGroups = 24;
  static final _unsafe = RegExp(r'[\x00-\x1f<>]');

  static bool validName(String input) {
    final name = input.trim();
    return name.isNotEmpty &&
        utf8.encode(name).length <= maxNameBytes &&
        !_unsafe.hasMatch(name);
  }

  factory PrivateBuild.fromGuide(
    SavedGuide guide,
    HeroEntry? hero,
    ItemCatalog catalog,
    AppLanguage language,
  ) {
    if (!validName(guide.name)) {
      throw const DraftFailure(DraftIssue.invalidName);
    }
    if (hero == null ||
        hero.id != guide.hero ||
        guide.hero <= 0 ||
        guide.hero > 0xffffffff) {
      throw const DraftFailure(DraftIssue.unavailableItems);
    }
    final groups = <GuideSection>[];
    for (final part in guide.sections) {
      if (part.items.isEmpty) continue;
      if (part.items.length > maxGroupItems ||
          groups.length >= maxGroups ||
          utf8.encode(part.name).length > 128 ||
          utf8.encode(part.note).length > 2048) {
        throw const DraftFailure(DraftIssue.tooLarge);
      }
      if (part.items.any(
        (id) => id <= 0 || id > 0xffffffff || catalog.byId[id]?.inShop != true,
      )) {
        throw const DraftFailure(DraftIssue.unavailableItems);
      }
      groups.add(
        GuideSection(
          part.name.trim(),
          List.unmodifiable(part.items),
          part.note,
          optional: part.optional,
        ),
      );
    }
    if (groups.isEmpty) throw const DraftFailure(DraftIssue.empty);
    if (guide.hasLegacyOrder) {
      throw const DraftFailure(DraftIssue.invalidSkills);
    }
    final skills = {
      for (final key in hero.skills)
        if (catalog.byName[key] case final skill? when skill.isAbility)
          skill.id,
    };
    final seen = <GuideStep>{};
    for (final step in guide.steps) {
      if (!skills.contains(step.skill) ||
          step.skill <= 0 ||
          step.skill > 0xffffffff ||
          !const {0, 1, 2, 5}.contains(step.cost) ||
          !seen.add(step)) {
        throw const DraftFailure(DraftIssue.invalidSkills);
      }
    }
    if (seen.length > 16) throw const DraftFailure(DraftIssue.invalidSkills);
    return PrivateBuild._(
      guide.hero,
      guide.name.trim(),
      List.unmodifiable(groups),
      List.unmodifiable(guide.steps),
      language,
    );
  }
}

abstract interface class DraftGateway {
  /// Read and check a snapshot. The user confirms the displayed account before
  /// the second step, which must reject a stale snapshot.
  Future<PendingDraft> prepare(PrivateBuild build);
}

final class PendingDraft {
  PendingDraft(this.account, this._write);
  final int account;
  final Future<void> Function() _write;
  bool _used = false;

  Future<void> commit() async {
    if (_used) throw const DraftFailure(DraftIssue.changed);
    _used = true;
    await _write();
  }
}
