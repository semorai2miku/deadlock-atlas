import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/catalog.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/atlas/private_build.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

/// A new guide has a local key only. It never inherits the ID of the last
/// community build the player happened to view.
Future<SavedGuide?> createGuide(BuildContext context) {
  final desk = AtlasScope.read(context);
  final t = context.l10n;
  final ids = desk.heroes.keys.toList();
  if (ids.isEmpty) return Future.value();
  var hero = ids.contains(desk.selectedHero) ? desk.selectedHero : ids.first;
  var title = '';
  return showDialog<SavedGuide>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        final suggestion = t.customBuild(desk.heroName(hero));
        void create() => Navigator.pop(
          context,
          SavedGuide.draft(
            hero,
            title.trim().isEmpty ? suggestion : title.trim(),
            [
              GuideSection(t.earlyGame, const [], ''),
              GuideSection(t.midGame, const [], ''),
              GuideSection(t.lateGame, const [], ''),
              GuideSection(t.optionalGroup, const [], '', optional: true),
            ],
          ),
        );
        return LumaDetailDialog(
          title: Text(t.newBuild),
          maxWidth: 430,
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              HeroChoice(
                value: hero,
                ids: ids,
                onChanged: (id) {
                  if (id != null) update(() => hero = id);
                },
              ),
              const SizedBox(height: 20),
              TextField(
                key: const Key('new-guide-name'),
                autofocus: true,
                decoration: InputDecoration(
                  labelText: t.buildName,
                  hintText: suggestion,
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                ),
                onChanged: (value) => title = value,
                onSubmitted: (_) => create(),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(t.cancel),
            ),
            FilledButton(onPressed: create, child: Text(t.create)),
          ],
        );
      },
    ),
  );
}

Future<GuideSection?> editGroup(
  BuildContext context, {
  GuideSection? existing,
  required int number,
}) {
  final t = context.l10n;
  var name = existing?.name ?? '';
  var note = existing?.note ?? '';
  var optional = existing?.optional ?? false;
  return showDialog<GuideSection>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => LumaDetailDialog(
        maxWidth: 440,
        title: Text(existing == null ? t.addGroup : t.editGroup),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const Key('group-name'),
              autofocus: true,
              initialValue: name,
              decoration: InputDecoration(
                labelText: t.groupName,
                hintText: t.groupNumber(number),
                floatingLabelBehavior: FloatingLabelBehavior.always,
              ),
              onChanged: (value) => name = value,
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const Key('group-note'),
              initialValue: note,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(labelText: t.groupNote),
              onChanged: (value) => note = value,
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t.optionalGroup),
              value: optional,
              onChanged: (v) => update(() => optional = v),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              GuideSection(
                name.trim().isEmpty ? t.groupNumber(number) : name.trim(),
                existing?.items ?? <int>[],
                note.trim(),
                optional: optional,
              ),
            ),
            child: Text(t.apply),
          ),
        ],
      ),
    ),
  );
}

Future<void> addPrivateGuide(
  BuildContext context,
  SavedGuide guide,
  ItemCatalog catalog,
) async {
  final desk = AtlasScope.read(context);
  final gateway = desk.drafts;
  if (gateway == null) return;
  final t = context.l10n;
  try {
    final build = PrivateBuild.fromGuide(
      guide,
      desk.heroes[guide.hero],
      catalog,
      desk.api.language,
    );
    final pending = await gateway.prepare(build);
    if (!context.mounted) return;
    final hero = desk.heroName(guide.hero);
    final confirmed = await ask(
      context,
      t.confirmExport,
      t.exportInfo(
        pending.account,
        build.name.startsWith('$hero · ')
            ? build.name
            : '$hero · ${build.name}',
      ),
      t.exportBuild,
    );
    if (!confirmed || !context.mounted) return;
    await pending.commit();
    if (context.mounted) notifyUser(context, t.exportSuccess);
  } on DraftFailure catch (failure) {
    if (!context.mounted) return;
    final message = switch (failure.issue) {
      DraftIssue.noAccount => t.noSteamAccount,
      DraftIssue.noCache => t.gameCacheMissing,
      DraftIssue.running => t.gameRunning,
      DraftIssue.changed => t.gameCacheChanged,
      DraftIssue.accountChanged => t.steamChanged,
      DraftIssue.unsupported => t.unknownCache,
      DraftIssue.access => t.gameCacheAccess,
      DraftIssue.duplicate => t.duplicateBuild,
      DraftIssue.full => t.gameCacheFull,
      DraftIssue.tooLarge => t.buildTooLarge,
      DraftIssue.unavailableItems => t.unknownItems,
      DraftIssue.invalidSkills => t.unknownSkills,
      DraftIssue.empty => t.noBuildItems,
      DraftIssue.invalidName => t.invalidBuildName,
    };
    notifyUser(context, message);
  }
}
