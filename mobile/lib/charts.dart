import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'i18n.dart';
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
  Widget build(BuildContext context) {
    final c = DwColors.of(context);
    return Semantics(
      label: 'Score $score out of 100. High starts at $threshold.',
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: score / 100),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) => CustomPaint(
          painter: _GaugePainter(
            value,
            threshold / 100,
            color,
            trackColor: c.border,
            tickColor: c.ink,
          ),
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
                    style: TextStyle(
                      fontSize: 46,
                      height: 1.1,
                      fontWeight: FontWeight.w700,
                      color: c.ink,
                    ),
                    children: [
                      TextSpan(
                        text: '/100',
                        style: TextStyle(fontSize: 16, color: c.muted),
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
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(
    this.value,
    this.threshold,
    this.color, {
    required this.trackColor,
    required this.tickColor,
  });
  final double value, threshold;
  final Color color, trackColor, tickColor;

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
    canvas.drawArc(rect, math.pi, math.pi, false, paint..color = trackColor);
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
        ..color = tickColor
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_GaugePainter old) =>
      old.value != value ||
      old.threshold != threshold ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.tickColor != tickColor;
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
    final c = DwColors.of(context);
    final points = widget.points;
    if (points.isEmpty) {
      return Text(tr(context, 'No trend data for this window.'));
    }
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
          trTrendReadout(context, p.label, p.deviations),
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
                painter: _TrendPainter(points, index, c),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.points, this.selected, this.colors);
  final List<TrendPoint> points;
  final int selected;
  final DwColors colors;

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

    final grid = Paint()..color = colors.border;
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
      ..drawPath(area, Paint()..color = kPrimary.withValues(alpha: .14))
      ..drawLine(
        Offset(at(selected).dx, top),
        Offset(at(selected).dx, bottom),
        Paint()..color = colors.muted,
      )
      ..drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..color = kPrimary,
      )
      ..drawCircle(at(selected), 7, Paint()..color = colors.surface)
      ..drawCircle(at(selected), 5, Paint()..color = kPrimary);

    for (final (i, p) in points.indexed) {
      final text = TextPainter(
        text: TextSpan(
          text: p.label,
          style: TextStyle(
            fontSize: 12,
            color: i == selected ? colors.ink : colors.muted,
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
      old.points != points ||
      old.selected != selected ||
      old.colors.isDark != colors.isDark;
}

/// Grey is this user's normal level, blue is now. Every bar shows its value.
class BaselineChart extends StatelessWidget {
  const BaselineChart({super.key, required this.channels});
  final List<ChannelComparison> channels;

  static const _baseline = Color(0xFF94A3B8);

  @override
  Widget build(BuildContext context) {
    final c = DwColors.of(context);
    final max = channels.fold(
      1,
      (m, ch) => math.max(m, math.max(ch.baseline, ch.current)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 16,
          children: [
            _legend(tr(context, 'Normal baseline'), _baseline, c.muted),
            _legend(tr(context, 'Current period'), kPrimary, c.muted),
          ],
        ),
        for (final ch in channels) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  ch.channel,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                '${ch.deltaPct > 0 ? '+' : ''}${ch.deltaPct}%',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 4),
          _bar(ch.baseline, max, _baseline, c.muted),
          const SizedBox(height: 2),
          _bar(ch.current, max, kPrimary, c.muted),
        ],
      ],
    );
  }

  Widget _legend(String label, Color color, Color muted) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 10, height: 10, color: color),
      const SizedBox(width: 6),
      Flexible(
        child: Text(label, style: TextStyle(color: muted, fontSize: 13)),
      ),
    ],
  );

  Widget _bar(int value, int max, Color color, Color muted) => Row(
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
          style: TextStyle(color: muted, fontSize: 13),
        ),
      ),
    ],
  );
}
