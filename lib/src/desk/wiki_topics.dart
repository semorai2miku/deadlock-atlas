import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/desk/lesson/elements.dart';
import 'package:luma/src/desk/lesson/lesson.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/wiki_reference.dart';
import 'package:luma/src/l10n/language.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

/// The outline stays in place while reading. Only the article scrolls.
class WikiTopics extends StatefulWidget {
  const WikiTopics(this.chapter, {super.key});
  final WikiChapter chapter;
  @override
  State<WikiTopics> createState() => _WikiTopicsState();
}

class _WikiTopicsState extends State<WikiTopics> {
  final _filter = TextEditingController();
  String? _selected;

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final book = AtlasScope.of(context).api.wiki;
    final all = book?.topics(widget.chapter) ?? const <WikiTopic>[];
    if (all.isEmpty) return Center(child: Text(context.l10n.wikiMissing));
    final term = _filter.text.trim();
    final otherMatches = term.isEmpty
        ? const <String>{}
        : {
            for (final topic
                in book!
                    .localized(
                      context.isEnglish ? AppLanguage.zh : AppLanguage.en,
                    )
                    .topics(widget.chapter))
              if (topic.matches(term)) topic.id,
          };
    final topics = all
        .where(
          (topic) =>
              term.isEmpty ||
              topic.matches(term) ||
              otherMatches.contains(topic.id),
        )
        .toList();
    final selected =
        topics.where((item) => item.id == _selected).firstOrNull ??
        topics.firstOrNull;
    final search = TextField(
      key: const Key('wiki-topic-search'),
      controller: _filter,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        hintText: context.l10n.wikiTopicSearch,
        isDense: true,
        prefixIcon: const Icon(Icons.search_rounded, size: 19),
        suffixIcon: _filter.text.isEmpty
            ? null
            : IconButton(
                tooltip: context.l10n.clearInput,
                onPressed: () => setState(_filter.clear),
                icon: const Icon(Icons.close_rounded, size: 17),
              ),
      ),
    );
    final content = selected == null
        ? Center(child: Text(context.l10n.wikiNoMatches))
        : _Article(selected, key: ValueKey(selected.id));
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LumaResponsive(
      select: (width) => width >= 724,
      builder: (wide) {
        if (!wide) {
          return Column(
            children: [
              Row(
                children: [
                  Expanded(child: search),
                  if (selected != null) ...[
                    const SizedBox(width: 8),
                    Flexible(
                      child: LumaSelect<String>(
                        key: const Key('wiki-topic-choose'),
                        value: selected.id,
                        options: [for (final topic in topics) topic.id],
                        label: (id) =>
                            topics.firstWhere((topic) => topic.id == id).title,
                        onChanged: (id) => setState(() => _selected = id),
                        width: 236,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Expanded(child: content),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: (context.isEnglish ? 262 : 234) * scale.clamp(1, 1.45),
              child: Column(
                children: [
                  search,
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView(
                      primary: false,
                      padding: const EdgeInsets.only(right: 5, bottom: 20),
                      children: [
                        for (final item in topics)
                          _Entry(
                            item,
                            selected == item,
                            () => setState(() => _selected = item.id),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: context.luma.gap),
            Expanded(child: content),
          ],
        );
      },
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry(this.topic, this.active, this.select);
  final WikiTopic topic;
  final bool active;
  final VoidCallback select;

  @override
  Widget build(BuildContext context) {
    final ink = active
        ? context.colors.onPrimaryContainer
        : context.colors.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        selected: active,
        child: Material(
          borderRadius: BorderRadius.circular(13),
          color: active ? context.colors.primaryContainer : Colors.transparent,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('wiki-topic-${topic.id}'),
            onTap: select,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: Row(
                children: [
                  Icon(topicIcon(topic.id), size: 18, color: ink),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      topic.title,
                      style: context.type.bodyMedium?.copyWith(
                        fontWeight: active ? FontWeight.bold : FontWeight.w500,
                        color: ink,
                      ),
                    ),
                  ),
                  if (active)
                    Icon(Icons.chevron_right_rounded, size: 18, color: ink),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Article extends StatelessWidget {
  const _Article(this.topic, {super.key});
  final WikiTopic topic;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final type = context.type;
    return LumaPanel(
      padding: EdgeInsets.zero,
      child: Expanded(
        child: SelectionArea(
          child: SingleChildScrollView(
            key: PageStorageKey('wiki-read-${topic.id}'),
            primary: false,
            padding: EdgeInsets.all(
              MediaQuery.sizeOf(context).width < 710 ? 16 : 28,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        topic.title,
                        key: const Key('wiki-article-title'),
                        style: type.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    WikiSourceButton.multiple(
                      topic.sources,
                      labels: topic.id == 'melee'
                          ? {
                              'Melee Attack': context.l10n.wikiMeleeAttack,
                              'Melee Damage': context.l10n.wikiMeleeDamage,
                              'Billy': context.l10n.wikiMeleeBilly,
                            }
                          : const {},
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  topic.lead,
                  style: type.bodyLarge?.copyWith(
                    height: 1.7,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                LayoutBuilder(
                  builder: (context, box) {
                    final lesson = WikiLesson(topic);
                    final parts = Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, part) in topic.parts.indexed) ...[
                          if (i > 0)
                            Divider(height: 32, color: context.luma.line),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.secondaryContainer,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  (i + 1).toString().padLeft(2, '0'),
                                  style: type.labelMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: colors.onSecondaryContainer,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  part.heading,
                                  style: type.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            part.body,
                            style: type.bodyLarge?.copyWith(height: 1.65),
                          ),
                        ],
                      ],
                    );
                    if (box.maxWidth < 770 ||
                        MediaQuery.textScalerOf(context).scale(14) > 17) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [lesson, const SizedBox(height: 24), parts],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 10, child: parts),
                        const SizedBox(width: 28),
                        Expanded(flex: 9, child: lesson),
                      ],
                    );
                  },
                ),
                if (topic.exercise case final exercise?) ...[
                  Divider(height: 40, color: context.luma.line),
                  WikiExerciseCard(exercise),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
