import 'package:flutter/services.dart';
import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/atlas/field_replay.dart';
import 'package:luma/src/desk/field/board.dart';
import 'package:luma/src/desk/field/layout.dart';
import 'package:luma/src/desk/report_widgets.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class ReplaySearch extends StatefulWidget {
  const ReplaySearch(this.map, {super.key});
  final FieldMap map;
  @override
  State<ReplaySearch> createState() => _ReplaySearchState();
}

class _ReplaySearchState extends State<ReplaySearch> {
  final input = TextEditingController();
  int? _id;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void _open() {
    final id = int.tryParse(input.text);
    if (id == null || id <= 0) {
      notifyUser(context, context.l10n.enterMatchNumber);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _id = id);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('field-match'),
                  controller: input,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: l.fieldReplayHint,
                    prefixIcon: const Icon(Icons.tag_rounded, size: 18),
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(15),
                  ],
                  keyboardType: TextInputType.number,
                  onSubmitted: (_) => _open(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('field-find'),
                onPressed: _open,
                child: Text(l.fieldView),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: _id == null
              ? Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.route_outlined,
                          size: 44,
                          color: context.colors.primary,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          l.fieldReplayEmpty,
                          style: context.type.titleMedium,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : ReplayReader(widget.map, _id!, key: ValueKey(_id)),
        ),
      ],
    );
  }
}

class ReplayReader extends StatelessWidget {
  const ReplayReader(this.map, this.id, {this.playhead, super.key});
  final FieldMap map;
  final int id;
  final ValueNotifier<int?>? playhead;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return QueryView<FieldReplay>(
      query: AtlasScope.read(context).api.replay(id),
      fallback: (context, problem, retry) => problem == null
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: SingleChildScrollView(
                child: LumaStatus.failure(
                  title: l.fieldReplayMissing,
                  retry: retry,
                ),
              ),
            ),
      builder: (context, result, refresh) {
        final replay = result.value;
        if (!replay.supported) return Center(child: Text(l.fieldWrongMode));
        if (!replay.hasPaths && !replay.hasEvents) {
          return Center(
            child: SingleChildScrollView(
              child: LumaStatus.failure(title: l.fieldNoPaths, retry: refresh),
            ),
          );
        }
        return _Playback(map, replay, playhead, refresh, key: ValueKey(id));
      },
    );
  }
}

class _Playback extends StatefulWidget {
  const _Playback(
    this.map,
    this.replay,
    this.playhead,
    this.refresh, {
    super.key,
  });
  final FieldMap map;
  final FieldReplay replay;
  final ValueNotifier<int?>? playhead;
  final VoidCallback refresh;
  @override
  State<_Playback> createState() => _PlaybackState();
}

class _PlaybackState extends State<_Playback> {
  late int _second = (widget.playhead?.value ?? 0).clamp(
    0,
    widget.replay.duration,
  );
  late final _sites = widget.map.sites
      .where((s) => s.objective != null)
      .toList();
  bool _trails = true;
  bool _deaths = true;
  int? _slot;
  int _jump = 0;

  void _seek(int second) {
    setState(() => _second = second);
    widget.playhead?.value = second;
  }

  void _pick(int slot) => setState(() => _slot = _slot == slot ? null : slot);

  void _go(FieldDeath event) {
    _deaths = true;
    _slot = event.slot;
    _jump++;
    _seek(event.second);
  }

  @override
  Widget build(BuildContext context) {
    final replay = widget.replay;
    final l = context.l10n;
    final desk = AtlasScope.read(context);
    final generation = _jump;
    final previous = replay.deaths.reversed
        .where((e) => e.second < _second)
        .firstOrNull;
    final next = replay.deaths.where((e) => e.second > _second).firstOrNull;
    final nearby = replay.deaths
        .where((e) => e.second <= _second && _second - e.second <= 6)
        .toList();
    return FieldSplit(
      board: FieldBoard(
        map: widget.map,
        sites: _sites,
        second: _second,
        replay: replay,
        slot: _slot,
        onTrack: _pick,
        trails: _trails,
        deaths: _deaths,
      ),
      footer: FieldTimeline(
        pauseSignal: _jump,
        second: _second,
        duration: replay.duration,
        seek: (v) {
          if (generation == _jump && _second != v) _seek(v);
        },
      ),
      panel: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FieldTitle(
            l.matchId(replay.match),
            trailing: IconButton(
              onPressed: widget.refresh,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              tooltip: l.retry,
            ),
          ),
          Text(
            replay.hasPaths ? l.fieldSamples : l.fieldEventsOnly,
            style: context.type.labelMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (replay.hasPaths)
                FieldChoice(
                  l.fieldTrails,
                  active: _trails,
                  icon: Icons.timeline_rounded,
                  onPressed: () => setState(() => _trails = !_trails),
                ),
              if (replay.deaths.isNotEmpty)
                FieldChoice(
                  l.fieldDeaths,
                  active: _deaths,
                  icon: Icons.close_rounded,
                  onPressed: () => setState(() => _deaths = !_deaths),
                ),
            ],
          ),
          if (replay.deaths.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                IconButton(
                  key: const Key('previous-death'),
                  tooltip: l.fieldLastDeath,
                  onPressed: previous == null ? null : () => _go(previous),
                  icon: const Icon(Icons.skip_previous_rounded),
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      nearby.isNotEmpty
                          ? durationText(nearby.last.second)
                          : (next == null
                                ? '—'
                                : '${l.fieldNext}   ${durationText(next.second)}'),
                      style: context.type.labelLarge,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('next-death'),
                  tooltip: l.fieldNextDeath,
                  onPressed: next == null ? null : () => _go(next),
                  icon: const Icon(Icons.skip_next_rounded),
                ),
              ],
            ),
            for (final death in nearby)
              if (replay.bySlot(death.slot) case final victim?)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      if (replay.bySlot(death.killer) case final killer?) ...[
                        HeroIcon(killer.hero, size: 20),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            desk.heroName(killer.hero),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(Icons.arrow_right_alt_rounded, size: 20),
                        const SizedBox(width: 6),
                      ],
                      HeroIcon(victim.hero, size: 20),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          desk.heroName(victim.hero),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
          ],
          for (final team in [0, 1]) ...[
            const Divider(height: 18),
            TeamLabel(team),
            const SizedBox(height: 5),
            for (final track in replay.tracks.where((e) => e.team == team))
              _HealthRow(
                track,
                replay.at(track, _second),
                selected: _slot == track.slot,
                onTap: () => _pick(track.slot),
              ),
          ],
        ],
      ),
    );
  }
}

class _HealthRow extends StatelessWidget {
  const _HealthRow(
    this.track,
    this.frame, {
    required this.selected,
    required this.onTap,
  });
  final FieldTrack track;
  final FieldSample? frame;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final percent = frame?.health;
    final name = AtlasScope.read(context).heroName(track.hero);
    return Material(
      color: selected ? context.colors.secondaryContainer : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        key: ValueKey('pick-track-${track.slot}'),
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          child: Row(
            children: [
              HeroIcon(track.hero, size: 23),
              const SizedBox(width: 8),
              Expanded(
                flex: 4,
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.bodyMedium,
                ),
              ),
              const SizedBox(width: 6),
              if (percent != null)
                Expanded(
                  flex: 2,
                  child: LinearProgressIndicator(
                    value: percent / 100,
                    minHeight: 4,
                    borderRadius: BorderRadius.circular(5),
                    color: teamColor(context, track.team),
                  ),
                ),
              const SizedBox(width: 7),
              Flexible(
                flex: 3,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    frame == null
                        ? l.fieldNoSample
                        : percent == 0
                        ? l.fieldDead
                        : percent == null
                        ? '—'
                        : '$percent%',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.type.labelMedium,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
