import 'package:material_ui/material_ui.dart';

class GitLabIcon extends StatelessWidget {
  final double size;

  const GitLabIcon({this.size = 24, super.key});

  @override
  Widget build(BuildContext context) {
    final color = IconTheme.of(context).color ?? Colors.black;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _GitLabIconPainter(color)),
    );
  }
}

class _GitLabIconPainter extends CustomPainter {
  final Color color;

  _GitLabIconPainter(this.color);

  static const _outline = [
    Offset(50, 96),
    Offset(2, 60),
    Offset(18, 8),
    Offset(34, 42),
    Offset(66, 42),
    Offset(82, 8),
    Offset(98, 60),
  ];

  static const _belly = [Offset(34, 42), Offset(66, 42), Offset(50, 96)];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 100);
    final body = Path()
      ..addPolygon(_outline, true)
      ..addPolygon(_belly, true)
      ..fillType = PathFillType.evenOdd;
    final paint = Paint()..color = color;
    canvas.drawPath(body, paint);
    canvas.drawPath(
      Path()..addPolygon([
        const Offset(40, 52),
        const Offset(60, 52),
        const Offset(50, 80),
      ], true),
      paint,
    );
  }

  @override
  bool shouldRepaint(_GitLabIconPainter oldDelegate) =>
      oldDelegate.color != color;
}
