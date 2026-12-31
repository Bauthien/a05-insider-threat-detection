import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'models.dart';
import 'widgets.dart';

/// Score dial with a tick where "High" starts, so the number has context.
class ScoreGauge extends StatelessWidget {
  const ScoreGauge({
    super.key,
    required this.score,
    required this.threshold,
    required this.color,
  });
  final int score, threshold;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Score $score out of 100. High starts at $threshold.',
    excludeSemantics: true,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: score / 100),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => CustomPaint(
        painter: _GaugePainter(value, threshold / 100, color),
        child: SizedBox(
          width: 190,
          height: 122,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.2,
              child: Text.rich(
                TextSpan(
                  text: '${(value * 100).round()}',
                  style: const TextStyle(
                    fontSize: 46,
                    height: 1.1,
                    fontWeight: FontWeight.w700,
                  ),
                  children: const [
                    TextSpan(
                      text: '/100',
                      style: TextStyle(fontSize: 16, color: kMuted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(this.value, this.threshold, this.color);
  final double value, threshold;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 14.0;
    final center = Offset(size.width / 2, size.height - 20);
    final radius = size.width / 2 - stroke;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi, false, paint..color = kLine);
    if (value > 0) {
      canvas.drawArc(
        rect,
        math.pi,
        math.pi * value,
        false,
        paint..color = color,
      );
    }
    final angle = math.pi * (1 + threshold);
    final direction = Offset(math.cos(angle), math.sin(angle));
    canvas.drawLine(
      center + direction * (radius - stroke / 2 - 2),
      center + direction * (radius + stroke / 2 + 2),
      Paint()
        ..color = kInk
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_GaugePainter old) =>
      old.value != value || old.threshold != threshold || old.color != color;
}

/// One line; touch or drag anywhere to read a point.
class TrendChart extends StatefulWidget {
  const TrendChart({super.key, required this.points});
  final List<TrendPoint> points;

  @override
  State<TrendChart> createState() => _TrendChartState();
}

class _TrendChartState extends State<TrendChart> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final points = widget.points;
    if (points.isEmpty) return const Text('No trend data for this window.');
    final index = (_selected ?? points.length - 1).clamp(0, points.length - 1);
    final p = points[index];

    void select(double x, double width) {
      final i = (x / width * points.length).floor();
      setState(() => _selected = i.clamp(0, points.length - 1));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${p.label}: ${p.deviations} unusual '
          '${p.deviations == 1 ? 'signal' : 'signals'}',
          key: const Key('trend-readout'),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Semantics(
          label: [for (final t in points) '${t.label} ${t.deviations}']
              .join(', '),
          child: LayoutBuilder(
            builder: (context, box) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => select(d.localPosition.dx, box.maxWidth),
              onHorizontalDragUpdate: (d) =>
                  select(d.localPosition.dx, box.maxWidth),
              child: CustomPaint(
                key: const Key('trend-chart'),
                size: Size(box.maxWidth, 130),
                painter: _TrendPainter(points, index),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.points, this.selected);
  final List<TrendPoint> points;
  final int selected;

  @override
  void paint(Canvas canvas, Size size) {
    const top = 10.0, labels = 24.0;
    final bottom = size.height - labels;
    final max = points.fold(1, (m, p) => math.max(m, p.deviations));
    final step = size.width / points.length;
    Offset at(int i) => Offset(
      step * (i + .5),
      bottom - (bottom - top) * points[i].deviations / max,
    );

    final grid = Paint()..color = kLine;
    for (final y in [top, (top + bottom) / 2, bottom]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final line = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < points.length; i++) {
      line.lineTo(at(i).dx, at(i).dy);
    }
    final area = Path.from(line)
      ..lineTo(at(points.length - 1).dx, bottom)
      ..lineTo(at(0).dx, bottom)
      ..close();
    canvas
      ..drawPath(area, Paint()..color = kPrimary.withValues(alpha: .1))
      ..drawLine(
        Offset(at(selected).dx, top),
        Offset(at(selected).dx, bottom),
        Paint()..color = kMuted,
      )
      ..drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..color = kPrimary,
      )
      ..drawCircle(at(selected), 7, Paint()..color = Colors.white)
      ..drawCircle(at(selected), 5, Paint()..color = kPrimary);

    for (final (i, p) in points.indexed) {
      final text = TextPainter(
        text: TextSpan(
          text: p.label,
          style: TextStyle(
            fontSize: 12,
            color: i == selected ? kInk : kMuted,
            fontWeight: i == selected ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(at(i).dx - text.width / 2, bottom + 6));
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.points != points || old.selected != selected;
}

/// Grey is this user's normal level, blue is now. Every bar shows its value.
class BaselineChart extends StatelessWidget {
  const BaselineChart({super.key, required this.channels});
  final List<ChannelComparison> channels;

  static const _baseline = Color(0xFF94A3B8);

  @override
  Widget build(BuildContext context) {
    final max = channels.fold(
      1,
      (m, c) => math.max(m, math.max(c.baseline, c.current)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 16,
          children: [
            _legend('Normal baseline', _baseline),
            _legend('Current period', kPrimary),
          ],
        ),
        for (final c in channels) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  c.channel,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                '${c.deltaPct > 0 ? '+' : ''}${c.deltaPct}%',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 4),
          _bar(c.baseline, max, _baseline),
          const SizedBox(height: 2),
          _bar(c.current, max, kPrimary),
        ],
      ],
    );
  }

  Widget _legend(String label, Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 10, height: 10, color: color),
      const SizedBox(width: 6),
      Flexible(
        child: Text(label, style: const TextStyle(color: kMuted, fontSize: 13)),
      ),
    ],
  );

  Widget _bar(int value, int max, Color color) => Row(
    children: [
      Expanded(
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: value / max,
            child: Container(
              height: 12,
              decoration: BoxDecoration(
                color: color,
                borderRadius: const BorderRadius.horizontal(
                  right: Radius.circular(4),
                ),
              ),
            ),
          ),
        ),
      ),
      SizedBox(
        width: 52,
        child: Text(
          '$value',
          textAlign: TextAlign.right,
          style: const TextStyle(color: kMuted, fontSize: 13),
        ),
      ),
    ],
  );
}
