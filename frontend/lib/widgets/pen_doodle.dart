import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:material_ui/material_ui.dart';

class PenDoodle extends CustomPainter {
  final Rect target;
  final Offset arrowFrom;
  final bool circle;
  final Color color;
  final Animation<double> progress;

  PenDoodle({
    required this.target,
    required this.arrowFrom,
    required this.circle,
    required this.color,
    required this.progress,
  }) : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.easeInOut.transform(progress.value);
    _pen(canvas, _oval(size), (t / 0.6).clamp(0.0, 1.0));
    final arrowT = ((t - 0.45) / 0.55).clamp(0.0, 1.0);
    final (shaft, tip, direction) = _arrow(size);
    _pen(canvas, shaft, arrowT);
    if (arrowT >= 1) _pen(canvas, _head(tip, direction), 1);
  }

  // Short segments with slowly varying width and ink, so the line reads as
  // drawn with a felt-tip pen rather than a solid vector stroke.
  void _pen(Canvas canvas, Path path, double fraction) {
    if (fraction <= 0) return;
    const step = 2.0;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt;
    var travelled = 0.0;
    for (final PathMetric metric in path.computeMetrics()) {
      final end = metric.length * fraction;
      var previous = metric.getTangentForOffset(0)!.position;
      for (var offset = step; offset <= end + step / 2; offset += step) {
        final at = math.min(offset, end);
        final position = metric.getTangentForOffset(at)!.position;
        final s = travelled + at;
        final pressure = math.min(
          1.0,
          math.min(at, metric.length - at) / _taperLength,
        );
        final ink =
            0.72 + 0.18 * math.sin(s * 0.09) + 0.1 * math.sin(s * 0.53 + 1.3);
        paint
          ..strokeWidth = 0.9 + 1.9 * pressure + 0.5 * math.sin(s * 0.05 + 0.7)
          ..color = color.withValues(
            alpha: (ink * (0.55 + 0.45 * pressure)).clamp(0.3, 1.0),
          );
        canvas.drawLine(previous, position, paint);
        previous = position;
      }
      travelled += metric.length;
    }
  }

  static const _taperLength = 14.0;
  static const _endOutward = 0.05;

  double get _exponent => circle ? 2.0 : 3.0;

  (double, double) _radii(Size area) {
    const edge = 4.0;
    const margin = 12.0;
    final center = target.center;
    final a = circle
        ? target.width / 2 + 8
        : math.min(
            target.width / 2 + margin,
            (math.min(center.dx, area.width - center.dx) - edge) /
                (1 + _endOutward),
          );
    final b = circle
        ? target.height / 2 + 8
        : math.min(
            target.height / 2 + margin,
            (math.min(center.dy, area.height - center.dy) - edge) /
                (1 + _endOutward),
          );
    return (a, b);
  }

  Path _oval(Size area) {
    final center = target.center;
    final (a, b) = _radii(area);
    final exponent = _exponent;
    final path = Path();
    const points = 104;
    const turns = 1.08;
    for (var i = 0; i <= points; i++) {
      final along = i / points;
      final angle = math.pi * (1.25 + 2 * turns * along);
      final spread = 1 + _endOutward * math.pow(along, 2);
      final c = math.cos(angle);
      final s = math.sin(angle);
      final point =
          center +
          Offset(
                a * c.sign * math.pow(c.abs(), 2 / exponent),
                b * s.sign * math.pow(s.abs(), 2 / exponent),
              ) *
              spread;
      i == 0
          ? path.moveTo(point.dx, point.dy)
          : path.lineTo(point.dx, point.dy);
    }
    return path;
  }

  // Aims where the oval still runs near its top or bottom, and stops just short
  // of the drawn line there; towards the ends it curves away from the arrow.
  (Path, Offset, Offset) _arrow(Size area) {
    const gap = 9.0;
    const reach = 0.6;
    final center = target.center;
    final (a, b) = _radii(area);
    final down = center.dy > arrowFrom.dy;
    final tipX = circle
        ? center.dx
        : (arrowFrom.dx + 40).clamp(
            center.dx - a * reach,
            center.dx + a * reach,
          );
    final across = ((tipX - center.dx) / a).abs();
    final halfHeight =
        b * math.pow(1 - math.pow(across, _exponent), 1 / _exponent);
    final tip = Offset(
      tipX,
      down ? center.dy - halfHeight - gap : center.dy + halfHeight + gap,
    );
    // Bows towards the corner above the tip: sideways first, then down into
    // the oval, so the head points at it rather than past it.
    final chord = tip - arrowFrom;
    final middle = arrowFrom + chord / 2;
    var normal = Offset(-chord.dy, chord.dx) / chord.distance;
    final corner = Offset(tip.dx, arrowFrom.dy) - middle;
    if (normal.dx * corner.dx + normal.dy * corner.dy < 0) normal = -normal;
    final control = middle + normal * chord.distance * 0.18;
    final shaft = Path()
      ..moveTo(arrowFrom.dx, arrowFrom.dy)
      ..quadraticBezierTo(control.dx, control.dy, tip.dx, tip.dy);
    final direction = tip - control;
    return (shaft, tip, direction / direction.distance);
  }

  Path _head(Offset tip, Offset direction) {
    const length = 14.0;
    const spread = 0.5;
    Offset wing(double angle) {
      final back = -direction;
      return tip +
          Offset(
                back.dx * math.cos(angle) - back.dy * math.sin(angle),
                back.dx * math.sin(angle) + back.dy * math.cos(angle),
              ) *
              length;
    }

    final left = wing(spread);
    final right = wing(-spread);
    return Path()
      ..moveTo(left.dx, left.dy)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(right.dx, right.dy);
  }

  @override
  bool shouldRepaint(PenDoodle oldDelegate) =>
      oldDelegate.target != target ||
      oldDelegate.arrowFrom != arrowFrom ||
      oldDelegate.color != color ||
      oldDelegate.circle != circle;
}
