import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:luma/src/atlas/field_clock.dart';
import 'package:luma/src/atlas/field_map.dart';
import 'package:luma/src/atlas/field_plan.dart';
import 'package:luma/src/atlas/field_replay.dart';
import 'package:luma/src/deadlock/api.dart';
import 'package:luma/src/desk/field/markers.dart';
import 'package:luma/src/desk/field/overlays.dart';
import 'package:luma/src/desk/field/positions.dart';
import 'package:luma/src/desk/field/projection.dart';
import 'package:luma/src/desk/field/terrain.dart';
import 'package:luma/src/desk/state.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:luma/src/l10n/strings.dart';
import 'package:material_ui/material_ui.dart';

class FieldBoard extends StatefulWidget {
  const FieldBoard({
    required this.map,
    required this.sites,
    required this.second,
    this.clock,
    this.selected,
    this.onSelect,
    this.plan,
    this.onPlan,
    this.replay,
    this.slot,
    this.onTrack,
    this.trails = true,
    this.deaths = true,
    super.key,
  });
  final FieldMap map;
  final List<FieldSite> sites;
  final int second;
  final FieldClock? clock;
  final FieldSite? selected;
  final ValueChanged<FieldSite>? onSelect;
  final FieldPlan? plan;
  final VoidCallback? onPlan;
  final FieldReplay? replay;
  final int? slot;
  final ValueChanged<int>? onTrack;
  final bool trails;
  final bool deaths;

  @override
  State<FieldBoard> createState() => _FieldBoardState();
}

class _FieldBoardState extends State<FieldBoard> {
  double _zoom = 1;
  Offset _pan = Offset.zero;
  bool _flip = false;
  bool _streets = true;
  FieldLens? _start;
  Offset _origin = Offset.zero;
  Offset? _press;
  bool _editing = false;
  final _stroke = ValueNotifier<int>(0);

  @override
  void dispose() {
    _stroke.dispose();
    super.dispose();
  }

  final _mapSurface = GlobalKey();
  bool _copying = false;

  Future<void> _copyMap() async {
    if (_copying) return;
    final copy = AtlasScope.read(context).copyImage;
    final layer = _mapSurface.currentContext?.findRenderObject();
    if (copy == null || layer is! RenderRepaintBoundary || layer.size.isEmpty) {
      return;
    }
    // 只截取当前视口，工具条、浮层和右侧面板在此边界之外。
    final ratio = min(
      MediaQuery.devicePixelRatioOf(context),
      min(
        4096 / layer.size.longestSide,
        sqrt(8388608 / layer.size.width / layer.size.height),
      ),
    );
    _copying = true;
    var copied = false;
    try {
      final image = await layer.toImage(pixelRatio: ratio);
      try {
        copied = await copy(image);
      } finally {
        image.dispose();
      }
    } on Exception {
      copied = false;
    } finally {
      _copying = false;
    }
    if (!mounted) return;
    notifyUser(
      context,
      copied ? context.l10n.fieldMapCopied : context.l10n.clipboardError,
    );
  }

  void _zoomTo(FieldLens current, double factor, [Offset? point]) {
    final focus = point ?? current.size.center(Offset.zero);
    setState(() {
      _zoom = (factor * current.zoom).clamp(1, 6);
      _pan = current.focus(focus, focus, _zoom);
    });
  }

  void _wheel(PointerSignalEvent event, FieldLens lens) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
    // In the stacked layout the wheel must be able to reach the controls below.
    final parent = Scrollable.maybeOf(context, axis: Axis.vertical);
    if (parent != null &&
        parent.position.hasContentDimensions &&
        parent.position.maxScrollExtent > 0) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      if (!mounted) return;
      _zoomTo(
        lens,
        exp(-event.scrollDelta.dy.clamp(-240, 240) / 440),
        event.localPosition,
      );
    });
  }

  void _tap(FieldLens lens, Offset p, List<TrackMarker> markers) {
    if (widget.plan case final plan?) {
      final point = lens.world(p);
      final hit = plan.hit(point, lens.unit);
      if (plan.tool == null ||
          plan.tool == PlanTool.route ||
          (plan.tool == PlanTool.position && hit is PlanHero)) {
        plan.select(hit?.id == plan.selected ? null : hit);
      } else if (lens.bounds.contains(p)) {
        if (!plan.tap(point)) {
          notifyUser(
            context,
            plan.tool == PlanTool.mark
                ? context.l10n.fieldPinLimit
                : context.l10n.fieldHeroLimit,
          );
        }
      }
      widget.onPlan?.call();
      return;
    }
    if (widget.replay != null) {
      for (final marker in markers) {
        if ((marker.center - p).distance < marker.size / 2 + 3) {
          widget.onTrack?.call(marker.track.slot);
          return;
        }
      }
      return;
    }
    FieldSite? nearest;
    var best = 17.0;
    for (final site in widget.sites) {
      final d = (lens.pixel(site.position) - p).distance;
      if (d < best) {
        best = d;
        nearest = site;
      }
    }
    if (nearest != null) widget.onSelect?.call(nearest);
  }

  void _begin(FieldLens lens, ScaleStartDetails d) {
    _start = lens;
    _origin = _press ?? d.localFocalPoint;
    _press = null;
    final plan = widget.plan;
    _editing = false;
    if (plan == null || d.pointerCount > 1) return;
    if (!lens.bounds.contains(_origin)) return;
    _editing = plan.begin(
      lens.world(_origin),
      unit: lens.unit,
      radius: lens.radius,
    );
    if (_editing) setState(() {});
    if (!_editing &&
        plan.tool == PlanTool.route &&
        plan.current.lines.length >= 64) {
      notifyUser(context, context.l10n.fieldRouteLimit);
    }
  }

  void _move(ScaleUpdateDetails d) {
    final lens = _start;
    if (lens == null) return;
    if (_editing && d.pointerCount > 1) {
      _editing = false;
      widget.plan?.cancel();
    }
    if (widget.plan != null && !_editing && d.pointerCount < 2) return;
    if (_editing) {
      final bounds = lens.bounds;
      final p = d.localFocalPoint;
      final plan = widget.plan!;
      plan.drag(
        lens.world(
          Offset(
            p.dx.clamp(bounds.left, bounds.right),
            p.dy.clamp(bounds.top, bounds.bottom),
          ),
        ),
      );
      if (plan.current.byId(plan.selected) is PlanHero) {
        // Portraits are positioned widgets. Only moving a hero needs layout.
        setState(() {});
      } else {
        _stroke.value++;
      }
      return;
    }
    setState(() {
      _zoom = (lens.zoom * d.scale).clamp(1, 6);
      _pan = lens.focus(_origin, d.localFocalPoint, _zoom);
    });
  }

  void _finish(ScaleEndDetails d) {
    _press = null;
    _start = null;
    if (!_editing) return;
    _editing = false;
    widget.plan?.finish();
    widget.onPlan?.call();
  }

  @override
  Widget build(BuildContext context) {
    final labels = context.l10n;
    final map = widget.map;
    final plan = widget.plan;
    final replay = widget.replay;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final base = FieldLens(size, map.radius, zoom: _zoom);
          final lens = FieldLens(
            size,
            map.radius,
            zoom: _zoom,
            pan: base.clamp(_pan, _zoom),
            flipped: _flip,
          );
          final markers = replay == null
              ? const <TrackMarker>[]
              : placeTracks(
                  replay,
                  lens,
                  widget.second,
                  selected: widget.slot,
                  deaths: widget.deaths,
                );
          Widget button(
            String text,
            IconData icon,
            VoidCallback? onTap, {
            bool active = false,
          }) {
            return IconButton(
              tooltip: text,
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              color: active ? const Color(0xff88d1ff) : Colors.white,
              disabledColor: Colors.white38,
              onPressed: onTap,
              icon: Icon(icon),
            );
          }

          return Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                key: plan != null ? _mapSurface : null,
                child: Listener(
                  key: const Key('field-surface'),
                  onPointerSignal: (e) => _wheel(e, lens),
                  onPointerDown: (e) => _press = e.localPosition,
                  onPointerCancel: (_) {
                    _press = null;
                    if (_editing) {
                      _editing = false;
                      _start = null;
                      plan?.cancel();
                      widget.onPlan?.call();
                    }
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    dragStartBehavior: DragStartBehavior.down,
                    onTapUp: (d) => _tap(lens, d.localPosition, markers),
                    onScaleStart: (d) => _begin(lens, d),
                    onScaleUpdate: _move,
                    onScaleEnd: _finish,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        RepaintBoundary(
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              CustomPaint(painter: TerrainPainter(map, lens)),
                              if (_streets)
                                Positioned.fromRect(
                                  rect: lens.bounds,
                                  child: IgnorePointer(
                                    child: RotatedBox(
                                      quarterTurns: _flip ? 2 : 0,
                                      child: Opacity(
                                        opacity: .58,
                                        child: AtlasImage(
                                          DeadlockApi.streetMap,
                                          size: lens.side,
                                          decodeSize: 1024,
                                          maxPixels: 1536,
                                          radius: 0,
                                          fit: BoxFit.fill,
                                          fallback: const SizedBox.shrink(),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              CustomPaint(painter: LanePainter(map, lens)),
                            ],
                          ),
                        ),
                        RepaintBoundary(
                          child: CustomPaint(
                            painter: SitePainter(
                              sites: widget.sites,
                              lens: lens,
                              second: widget.second,
                              selected: widget.selected,
                              clock: widget.clock,
                              replay: replay,
                            ),
                          ),
                        ),
                        if (plan != null) ...[
                          for (final active in [false, true])
                            RepaintBoundary(
                              child: CustomPaint(
                                painter: PlanPainter(
                                  plan,
                                  lens,
                                  DefaultTextStyle.of(context).style,
                                  motion: active ? _stroke : null,
                                ),
                              ),
                            ),
                          for (final h in plan.current.heroes)
                            FieldPortrait(
                              key: ValueKey('plan-hero-${h.hero}'),
                              hero: h.hero,
                              team: h.team,
                              focused: h.id == plan.selected,
                              center: lens.pixel(h.point),
                            ),
                        ],
                        if (replay != null) ...[
                          CustomPaint(
                            painter: TracksPainter(
                              replay,
                              lens,
                              widget.second,
                              widget.slot,
                              widget.trails,
                              false,
                            ),
                          ),
                          CustomPaint(painter: MarkerLinks(markers)),
                          for (final marker in markers)
                            FieldPortrait(
                              key: ValueKey('track-${marker.track.slot}'),
                              hero: marker.track.hero,
                              team: marker.track.team,
                              center: marker.center,
                              focused: marker.track.slot == widget.slot,
                              health: marker.health,
                              size: marker.size,
                            ),
                          if (widget.deaths)
                            IgnorePointer(
                              child: CustomPaint(
                                painter: TracksPainter(
                                  replay,
                                  lens,
                                  widget.second,
                                  widget.slot,
                                  false,
                                  true,
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 10,
                top: 10,
                child: Material(
                  color: const Color(0xe5101b28),
                  borderRadius: BorderRadius.circular(14),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      button(
                        labels.fieldMinimap,
                        Icons.layers_outlined,
                        () => setState(() => _streets = !_streets),
                        active: _streets,
                      ),
                      button(
                        labels.fieldFlip,
                        Icons.screen_rotation_alt_rounded,
                        () => setState(() {
                          _flip = !_flip;
                          _pan = -_pan;
                        }),
                        active: _flip,
                      ),
                      if (plan != null &&
                          AtlasScope.read(context).copyImage != null)
                        button(
                          labels.fieldCopyMap,
                          Icons.copy_all_rounded,
                          _copyMap,
                        ),
                    ],
                  ),
                ),
              ),
              Positioned(
                bottom: 10,
                right: 10,
                child: Material(
                  color: const Color(0xe5101b28),
                  borderRadius: BorderRadius.circular(14),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      button(
                        labels.fieldZoomOut,
                        Icons.remove_rounded,
                        _zoom > 1 ? () => _zoomTo(lens, 1 / 1.4) : null,
                      ),
                      button(
                        labels.fieldFit,
                        Icons.center_focus_strong_rounded,
                        () => setState(() {
                          _zoom = 1;
                          _pan = Offset.zero;
                        }),
                      ),
                      button(
                        labels.fieldZoomIn,
                        Icons.add_rounded,
                        _zoom < 6 ? () => _zoomTo(lens, 1.4) : null,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
