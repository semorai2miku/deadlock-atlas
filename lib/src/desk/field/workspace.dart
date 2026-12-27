import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/atlas/wiki.dart';
import 'package:luma/src/desk/field/layout.dart';
import 'package:luma/src/desk/field/replay.dart';
import 'package:luma/src/desk/field/resources.dart';
import 'package:luma/src/desk/field/source.dart';
import 'package:luma/src/desk/field/tactics.dart';
import 'package:luma/src/desk/wiki_topics.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

enum _Mode { resources, plan, replay, guide }

class FieldWorkspace extends StatelessWidget {
  const FieldWorkspace({super.key});
  @override
  Widget build(BuildContext context) => FieldSource(
    fallback: const WikiTopics(WikiChapter.map),
    builder: (map) => _Modes(map),
  );
}

class _Modes extends StatefulWidget {
  const _Modes(this.map);
  final FieldMap map;
  @override
  State<_Modes> createState() => _ModesState();
}

class _ModesState extends State<_Modes> {
  _Mode _selected = _Mode.resources;
  final _visited = {_Mode.resources};
  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final options = [
      (l.fieldResources, Icons.layers_outlined),
      (l.fieldPlan, Icons.gesture_rounded),
      (l.fieldReplayShort, Icons.slow_motion_video_rounded),
      (l.fieldRead, Icons.menu_book_rounded),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final mode in _Mode.values)
                Padding(
                  padding: const EdgeInsets.only(right: 7),
                  child: FieldChoice(
                    options[mode.index].$1,
                    key: ValueKey('field-${mode.name}'),
                    icon: options[mode.index].$2,
                    active: mode == _selected,
                    onPressed: () {
                      FocusManager.instance.primaryFocus?.unfocus();
                      Tooltip.dismissAllToolTips();
                      setState(() {
                        _selected = mode;
                        _visited.add(mode);
                      });
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: IndexedStack(
            index: _selected.index,
            sizing: StackFit.expand,
            children: [
              for (final mode in _Mode.values)
                if (!_visited.contains(mode))
                  const SizedBox.shrink()
                else
                  LumaRetainedPage(
                    key: ValueKey(mode),
                    active: _selected == mode,
                    child: switch (mode) {
                      _Mode.resources => FieldResources(widget.map),
                      _Mode.plan => FieldTactics(widget.map),
                      _Mode.replay => ReplaySearch(widget.map),
                      _Mode.guide => const WikiTopics(WikiChapter.map),
                    },
                  ),
            ],
          ),
        ),
      ],
    );
  }
}
