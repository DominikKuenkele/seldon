import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';

class SeldonMark extends StatelessWidget {
  final double size;
  final Color? color;

  const SeldonMark({this.size = 96, this.color, super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: 'Seldon',
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _SeldonMarkPainter(color)),
      ),
    );
  }
}

class _SeldonMarkPainter extends CustomPainter {
  final Color? color;

  _SeldonMarkPainter(this.color);

  static const _bounds = Rect.fromLTRB(422, 226, 876, 793);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(
      size.width / _bounds.width,
      size.height / _bounds.height,
    );
    canvas
      ..translate(
        (size.width - _bounds.width * scale) / 2,
        (size.height - _bounds.height * scale) / 2,
      )
      ..scale(scale)
      ..translate(-_bounds.left, -_bounds.top);

    _stroke(
      canvas,
      Path()
        ..moveTo(479, 373)
        ..lineTo(695, 272),
      20,
      _gradient(const Offset(523, 352), const Offset(653, 291), [
        AppStyles.brandCoral,
        AppStyles.brandAmber,
      ]),
    );
    _stroke(
      canvas,
      Path()
        ..moveTo(479, 373)
        ..lineTo(704, 481),
      20,
      _gradient(const Offset(523, 394), const Offset(660, 460), [
        AppStyles.brandCoral,
        AppStyles.brandPink,
      ]),
    );
    _stroke(
      canvas,
      Path()
        ..moveTo(704, 481)
        ..lineTo(598, 543)
        ..quadraticBezierTo(566, 562, 528, 562)
        ..lineTo(471, 572),
      20,
      _gradient(const Offset(658, 499), const Offset(517, 554), [
        AppStyles.brandPink,
        AppStyles.brandTeal,
      ]),
    );

    final arrow = _gradient(
      const Offset(722, 435),
      const Offset(862, 418),
      [AppStyles.brandPink, AppStyles.brandAmber, AppStyles.brandAmberDeep],
      [0, 0.4, 1],
    );
    _stroke(
      canvas,
      Path()
        ..moveTo(714, 440)
        ..quadraticBezierTo(738, 418, 772, 418)
        ..lineTo(840, 418),
      18,
      arrow,
    );
    canvas.drawPath(
      Path()
        ..moveTo(824, 388)
        ..lineTo(876, 418)
        ..lineTo(824, 448)
        ..quadraticBezierTo(840, 418, 824, 388)
        ..close(),
      _fill(arrow),
    );

    _stroke(
      canvas,
      Path()
        ..moveTo(471, 572)
        ..quadraticBezierTo(502, 588, 516, 612)
        ..lineTo(545, 664)
        ..quadraticBezierTo(559, 690, 588, 690)
        ..lineTo(732, 690)
        ..quadraticBezierTo(752, 690, 764, 672)
        ..lineTo(794, 634),
      28,
      _gradient(const Offset(514, 594), const Offset(794, 690), [
        AppStyles.brandTeal,
        AppStyles.brandTealDeep,
      ]),
    );

    for (final (center, radius, nodeColor) in const [
      (Offset(695, 272), 46.0, AppStyles.brandAmber),
      (Offset(479, 373), 49.0, AppStyles.brandCoral),
      (Offset(704, 481), 49.0, AppStyles.brandPink),
      (Offset(471, 572), 49.0, AppStyles.brandTeal),
      (Offset(578, 758), 35.0, AppStyles.brandTealDeep),
      (Offset(710, 758), 35.0, AppStyles.brandTealDeep),
    ]) {
      canvas.drawCircle(center, radius, Paint()..color = color ?? nodeColor);
    }
  }

  ui.Gradient? _gradient(
    Offset from,
    Offset to,
    List<Color> colors, [
    List<double>? stops,
  ]) => color == null ? ui.Gradient.linear(from, to, colors, stops) : null;

  Paint _fill(ui.Gradient? gradient) {
    final paint = Paint()..color = color ?? Colors.black;
    if (gradient != null) paint.shader = gradient;
    return paint;
  }

  void _stroke(Canvas canvas, Path path, double width, ui.Gradient? gradient) {
    canvas.drawPath(
      path,
      _fill(gradient)
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SeldonMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}
