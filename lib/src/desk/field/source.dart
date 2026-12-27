import 'dart:convert';

import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

/// Decode the small map once per WIKI revision, never during timeline ticks.
class FieldSource extends StatefulWidget {
  const FieldSource({required this.builder, this.fallback, super.key});
  final Widget Function(FieldMap) builder;
  final Widget? fallback;
  @override
  State<FieldSource> createState() => _FieldSourceState();
}

class _FieldSourceState extends State<FieldSource> {
  int? _revision;
  FieldMap? _map;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final book = AtlasScope.of(context).api.wiki;
    if (_revision == book?.revision) return;
    _revision = book?.revision;
    final source = book?.catalog('assets/map');
    try {
      _map = book == null
          ? null
          : WikiBook.parseMap(
              book.revision,
              source == null ? null : jsonDecode(source.body),
            );
    } on FormatException {
      _map = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_map case final map?) {
      return KeyedSubtree(key: ValueKey(_revision), child: widget.builder(map));
    }
    return widget.fallback ?? Center(child: Text(context.l10n.wikiMissing));
  }
}
