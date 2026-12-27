import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/library.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class BookmarkBuild extends StatefulWidget {
  const BookmarkBuild(this.original, {this.label = false, super.key});

  final SavedGuide original;
  final bool label;

  @override
  State<BookmarkBuild> createState() => _BookmarkBuildState();
}

class _BookmarkBuildState extends State<BookmarkBuild> {
  bool _busy = false;

  Future<void> _save(bool remove) async {
    if (_busy) return;
    setState(() => _busy = true);
    final original = widget.original;
    final ok = await AtlasScope.read(context)
        .change((library) => library.bookmark(original, remove: remove));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) notifyUser(context, context.l10n.saveError);
  }

  @override
  Widget build(BuildContext context) {
    final guide = widget.original;
    final saved = AtlasScope.of(context).library
        .bookmarked(guide.hero, guide.id);
    final title = saved
        ? context.l10n.removeBookmark
        : context.l10n.bookmarkBuild;
    final icon = Icon(
      saved ? Icons.star_rounded : Icons.star_outline_rounded,
      size: 21,
      color: saved ? context.colors.primary : null,
    );
    final key = ValueKey('bookmark-${guide.hero}-${guide.id}');
    final VoidCallback? tap = _busy ? null : () => _save(saved);
    return widget.label
        ? TextButton.icon(
            key: key,
            onPressed: tap,
            icon: icon,
            label: Text(title),
          )
        : IconButton(
            key: key,
            tooltip: title,
            icon: icon,
            onPressed: tap,
            visualDensity: VisualDensity.compact,
          );
  }
}

class EquipmentKindBadge extends StatelessWidget {
  const EquipmentKindBadge(this.optional, {this.small = false, super.key});
  final bool optional;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tone = optional ? colors.tertiary : colors.primary;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: small ? 6 : 9,
        vertical: small ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        optional ? context.l10n.optionalGroup : context.l10n.standardGear,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.type.labelSmall?.copyWith(
          color: tone,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
