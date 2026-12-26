import 'package:luma/luma_ui.dart';
import 'package:luma/src/atlas/reports.dart';
import 'package:luma/src/desk/report_widgets.dart';
import 'package:luma/src/desk/widgets.dart';
import 'package:material_ui/material_ui.dart';

class ReportTrends extends StatefulWidget {
  const ReportTrends(this.match, {super.key});
  final MatchReport match;

  @override
  State<ReportTrends> createState() => _ReportTrendsState();
}

class _ReportTrendsState extends State<ReportTrends> {
  TrendMetric _metric = TrendMetric.economy;

  @override
  Widget build(BuildContext context) {
    final match = widget.match;
    final points = match.trend(_metric);
    return ListView(
      padding: EdgeInsets.only(bottom: context.luma.gap),
      children: [
        LumaPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final metric in TrendMetric.values)
                    ChoiceChip(
                      label: Text(metric.label),
                      showCheckmark: false,
                      selected: _metric == metric,
                      onSelected: (_) => setState(() => _metric = metric),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (points.isEmpty)
                const Text('缺少双方同一时刻的完整采样，可在下方查看已公开的结算值。')
              else
                _TrendChart(points, key: ValueKey((match, _metric))),
            ],
          ),
        ),
        SizedBox(height: context.luma.gap),
        LumaPanel(
          title: '结算对比',
          child: Column(
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [TeamLabel(0), TeamLabel(1)],
              ),
              _Comparison(match, '经济', (p) => p.performance.souls),
              _Comparison(match, '玩家伤害', (p) => p.damage),
              _Comparison(match, '目标伤害', (p) => p.combat.objective),
              _Comparison(match, '承受伤害', (p) => p.taken),
              _Comparison(match, '治疗', (p) => p.healing),
              _Comparison(match, '正补', (p) => p.lastHits),
              _Comparison(match, '反补', (p) => p.denies),
            ],
          ),
        ),
      ],
    );
  }
}

/// 折线按实际秒数布局。指针吸附到最近的公开采样，不插值生成中间统计。
class _TrendChart extends StatefulWidget {
  const _TrendChart(this.points, {super.key});
  final List<TeamSample> points;
  @override
  State<_TrendChart> createState() => _TrendChartState();
}

class _TrendChartState extends State<_TrendChart> {
  int? _index;

  void _point(double position) {
    final points = widget.points;
    final time =
        points.first.time +
        (points.last.time - points.first.time) * position.clamp(0, 1);
    var nearest = 0;
    for (var i = 1; i < points.length; i++) {
      if ((time - points[i].time).abs() < (time - points[nearest].time).abs()) {
        nearest = i;
      }
    }
    if (_index != nearest) setState(() => _index = nearest);
  }

  @override
  Widget build(BuildContext context) {
    final points = widget.points;
    final current = _index ?? points.length - 1;
    final point = points[current];
    final values = point.values;
    final diff = values.first - values.second;
    final one = teamColor(context, 0), two = teamColor(context, 1);
    final text = context.type.titleSmall?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 18,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(durationText(point.time), style: text),
            Text(
              '队伍 1  ${amount(values.first)}',
              style: text?.copyWith(color: one),
            ),
            Text(
              '队伍 2  ${amount(values.second)}',
              style: text?.copyWith(color: two),
            ),
            Text(
              diff == 0
                  ? '双方持平'
                  : '${sideName(diff > 0 ? 0 : 1)}领先 ${amount(diff.abs())}',
              style: context.type.bodySmall,
            ),
          ],
        ),
        if (points.length > 1) ...[
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, box) {
              void pick(Offset offset) => _point(offset.dx / box.maxWidth);
              String spoken(TeamSample sample) =>
                  '${durationText(sample.time)}，队伍一 ${sample.values.first}，队伍二 ${sample.values.second}';
              return Semantics(
                label: '双方采样趋势，共 ${points.length} 个时刻',
                value: spoken(point),
                increasedValue: current + 1 < points.length
                    ? spoken(points[current + 1])
                    : null,
                decreasedValue: current > 0
                    ? spoken(points[current - 1])
                    : null,
                onIncrease: current + 1 < points.length
                    ? () => setState(() => _index = current + 1)
                    : null,
                onDecrease: current > 0
                    ? () => setState(() => _index = current - 1)
                    : null,
                child: MouseRegion(
                  cursor: SystemMouseCursors.precise,
                  onHover: (event) => pick(event.localPosition),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (event) => pick(event.localPosition),
                    onHorizontalDragUpdate: (event) =>
                        pick(event.localPosition),
                    child: RepaintBoundary(
                      child: CustomPaint(
                        key: const Key('team-trend'),
                        size: Size(box.maxWidth, 168),
                        painter: _Plot(
                          points,
                          current,
                          one,
                          two,
                          context.luma.line,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                durationText(points.first.time),
                style: context.type.bodySmall,
              ),
              Text(
                durationText(points.last.time),
                style: context.type.bodySmall,
              ),
            ],
          ),
          Row(
            children: [
              IconButton(
                tooltip: '上个采样',
                onPressed: current > 0
                    ? () => setState(() => _index = current - 1)
                    : null,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Text(
                  '移动指针或点按曲线查看 ${points.length} 个采样点',
                  textAlign: TextAlign.center,
                  style: context.type.bodySmall,
                ),
              ),
              IconButton(
                tooltip: '下个采样',
                onPressed: current + 1 < points.length
                    ? () => setState(() => _index = current + 1)
                    : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
        ] else
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('本场仅有一个完整采样。', style: context.type.bodySmall),
          ),
      ],
    );
  }
}

class _Plot extends CustomPainter {
  const _Plot(this.points, this.selected, this.first, this.second, this.line);
  final List<TeamSample> points;
  final int selected;
  final Color first;
  final Color second;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    var maximum = 1;
    for (final p in points) {
      if (p.values.first > maximum) maximum = p.values.first;
      if (p.values.second > maximum) maximum = p.values.second;
    }
    double x(int t) =>
        (t - points.first.time) /
            (points.last.time - points.first.time) *
            (size.width - 10) +
        5;
    double y(int v) => (1 - v / maximum) * (size.height - 16) + 8;
    final grid = Paint()
      ..color = line
      ..strokeWidth = 1;
    for (var i = 0; i < 5; i++) {
      final dy = 8 + (size.height - 16) * i / 4;
      canvas.drawLine(Offset(5, dy), Offset(size.width - 5, dy), grid);
    }
    final cursor = x(points[selected].time);
    canvas.drawLine(
      Offset(cursor, 0),
      Offset(cursor, size.height),
      grid..strokeWidth = 2,
    );
    for (final side in [0, 1]) {
      final color = side == 0 ? first : second;
      Offset coordinate(TeamSample p) =>
          Offset(x(p.time), y(side == 0 ? p.values.first : p.values.second));
      final path = Path()..addPolygon(points.map(coordinate).toList(), false);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color;
      canvas.drawPath(path, paint);
      paint.style = PaintingStyle.fill;
      for (final (i, p) in points.indexed) {
        canvas.drawCircle(coordinate(p), i == selected ? 5.0 : 2.5, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Plot old) =>
      points != old.points ||
      selected != old.selected ||
      first != old.first ||
      second != old.second ||
      line != old.line;
}

class _Comparison extends StatelessWidget {
  const _Comparison(this.match, this.label, this.read);
  final MatchReport match;
  final String label;
  final int? Function(Participant) read;
  @override
  Widget build(BuildContext context) {
    final a = match.total(0, read), b = match.total(1, read);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  amount(a),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(label, style: context.type.bodySmall),
              Expanded(
                child: Text(
                  amount(b),
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: a != null && b != null && a + b > 0 ? a / (a + b) : 0,
            color: teamColor(context, 0),
            backgroundColor: a == null || b == null || a + b == 0
                ? context.luma.line
                : teamColor(context, 1),
            borderRadius: BorderRadius.circular(4),
            minHeight: 5,
          ),
        ],
      ),
    );
  }
}
