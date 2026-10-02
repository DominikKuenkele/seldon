import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../constants/app_styles.dart';
import '../../models/ordering_graph.dart';

class PrecedenceMatrix {
  static const cell = 14.0;
  static const labelSize = 120.0;

  static Size size(OrderingGraph graph) =>
      Size.square(labelSize + graph.length * cell + 8);

  static int? nodeAt(OrderingGraph graph, Offset position) {
    final row = ((position.dy - labelSize) / cell).floor();
    final column = ((position.dx - labelSize) / cell).floor();
    if (position.dx < labelSize && row >= 0 && row < graph.length) return row;
    if (position.dy < labelSize && column >= 0 && column < graph.length) {
      return column;
    }
    if (row >= 0 && row < graph.length) return row;
    return null;
  }
}

class PrecedenceMatrixPainter extends CustomPainter {
  final OrderingGraph graph;
  final List<OrderedPair> pairs;
  final int? selected;

  PrecedenceMatrixPainter({
    required this.graph,
    required this.pairs,
    this.selected,
  });

  Rect _cell(int row, int column) => Rect.fromLTWH(
    PrecedenceMatrix.labelSize + column * PrecedenceMatrix.cell,
    PrecedenceMatrix.labelSize + row * PrecedenceMatrix.cell,
    PrecedenceMatrix.cell,
    PrecedenceMatrix.cell,
  );

  @override
  void paint(Canvas canvas, Size size) {
    const cell = PrecedenceMatrix.cell;
    const label = PrecedenceMatrix.labelSize;
    final n = graph.length;
    final grid = label + n * cell;
    final selected = this.selected;

    if (selected != null) {
      final band = Paint()..color = AppStyles.lightGray;
      canvas
        ..drawRect(Rect.fromLTWH(0, label + selected * cell, grid, cell), band)
        ..drawRect(Rect.fromLTWH(label + selected * cell, 0, cell, grid), band);
    }

    for (var i = 0; i < n; i++) {
      canvas.drawRect(_cell(i, i), Paint()..color = AppStyles.lineGray);
    }

    for (final pair in pairs) {
      final involved =
          selected == null ||
          pair.earlier == selected ||
          pair.later == selected;
      double alpha(double weight) =>
          (0.15 + 0.85 * graph.relativeStrength(weight)) *
          (involved ? 1 : 0.15);
      if (pair.agreeing > 0) {
        canvas.drawRect(
          _cell(pair.earlier, pair.later).deflate(0.5),
          Paint()
            ..color = AppStyles.textGray.withValues(
              alpha: alpha(pair.agreeing),
            ),
        );
      }
      if (pair.opposing > 0) {
        final rect = _cell(pair.later, pair.earlier).deflate(0.5);
        final color = pair.isConflict ? AppStyles.danger : AppStyles.textGray;
        canvas.drawRect(
          rect,
          Paint()..color = color.withValues(alpha: alpha(pair.opposing)),
        );
        if (pair.isReversed) {
          canvas.drawRect(
            rect.deflate(0.75),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5
              ..color = AppStyles.danger,
          );
        }
      }
    }

    final lines = Paint()
      ..color = AppStyles.lineGray
      ..strokeWidth = 0.5;
    for (var i = 0; i <= n; i++) {
      final offset = label + i * cell;
      canvas
        ..drawLine(Offset(label, offset), Offset(grid, offset), lines)
        ..drawLine(Offset(offset, label), Offset(offset, grid), lines);
    }

    for (var node = 0; node < n; node++) {
      final text = TextPainter(
        text: TextSpan(
          text: graph.name(node),
          style: TextStyle(
            fontFamily: AppStyles.fontFamily,
            fontSize: 10,
            color: graph.isOrdered(node)
                ? AppStyles.primaryBlack
                : AppStyles.textGray,
            fontWeight: node == selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
        maxLines: 1,
        ellipsis: '...',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: label - 8);
      final middle = label + (node + 0.5) * cell - text.height / 2;
      text.paint(canvas, Offset(label - 4 - text.width, middle));
      canvas
        ..save()
        ..translate(middle, label - 4)
        ..rotate(-math.pi / 2);
      text.paint(canvas, Offset.zero);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(PrecedenceMatrixPainter oldDelegate) =>
      oldDelegate.graph != graph ||
      oldDelegate.pairs != pairs ||
      oldDelegate.selected != selected;
}
