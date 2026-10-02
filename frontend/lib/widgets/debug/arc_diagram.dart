import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../constants/app_styles.dart';
import '../../models/ordering_graph.dart';

class ArcDiagram {
  static const rowHeight = 28.0;
  static const padding = 16.0;
  static const nameWidth = 170.0;

  static Size size(OrderingGraph graph, double width) =>
      Size(width, graph.length * rowHeight + 2 * padding);

  static int? nodeAt(OrderingGraph graph, Offset position) {
    final row = ((position.dy - padding) / rowHeight).floor();
    return row >= 0 && row < graph.length ? row : null;
  }
}

class ArcDiagramPainter extends CustomPainter {
  final OrderingGraph graph;
  final List<OrderedPair> pairs;
  final int? selected;

  ArcDiagramPainter({required this.graph, required this.pairs, this.selected});

  double _rowY(int node) =>
      ArcDiagram.padding + (node + 0.5) * ArcDiagram.rowHeight;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.width / 2;
    final leftAnchor = center - ArcDiagram.nameWidth / 2 - 6;
    final rightAnchor = center + ArcDiagram.nameWidth / 2 + 6;
    final maxBulge = math.max(leftAnchor - 8, 8.0);
    final selected = this.selected;

    if (selected != null) {
      canvas.drawRect(
        Rect.fromLTWH(
          0,
          _rowY(selected) - ArcDiagram.rowHeight / 2,
          size.width,
          ArcDiagram.rowHeight,
        ),
        Paint()..color = AppStyles.lightGray,
      );
    }

    void arc(
      int from,
      int to,
      double weight,
      Color color,
      double anchor,
      double side, {
      required bool involved,
      bool emphasized = false,
    }) {
      final strength = graph.relativeStrength(weight);
      final y1 = _rowY(from);
      final y2 = _rowY(to);
      final outward = side * math.min((y2 - y1) * 0.6, maxBulge);
      final alpha = emphasized ? 1.0 : 0.15 + 0.85 * strength;
      canvas.drawPath(
        Path()
          ..moveTo(anchor, y1)
          ..cubicTo(anchor + outward, y1, anchor + outward, y2, anchor, y2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.5 + 2.5 * strength + (emphasized ? 1 : 0)
          ..color = color.withValues(alpha: alpha * (involved ? 1 : 0.08)),
      );
    }

    for (final pair in pairs) {
      final involved =
          selected == null ||
          pair.earlier == selected ||
          pair.later == selected;
      if (pair.agreeing > 0) {
        arc(
          pair.earlier,
          pair.later,
          pair.agreeing,
          AppStyles.textGray,
          leftAnchor,
          -1,
          involved: involved,
        );
      }
      if (pair.opposing > 0) {
        arc(
          pair.earlier,
          pair.later,
          pair.opposing,
          pair.isConflict ? AppStyles.danger : AppStyles.textGray,
          rightAnchor,
          1,
          involved: involved,
          emphasized: pair.isReversed,
        );
      }
    }

    var separatorDrawn = false;
    for (var node = 0; node < graph.length; node++) {
      final ordered = graph.isOrdered(node);
      if (!ordered && !separatorDrawn) {
        separatorDrawn = true;
        final y = ArcDiagram.padding + node * ArcDiagram.rowHeight;
        for (var x = 0.0; x < size.width; x += 8) {
          canvas.drawLine(
            Offset(x, y),
            Offset(x + 4, y),
            Paint()..color = AppStyles.lineGray,
          );
        }
      }
      final label = TextPainter(
        text: TextSpan(
          text: '${ordered ? '${node + 1}' : '–'}  ${graph.name(node)}',
          style: TextStyle(
            fontFamily: AppStyles.fontFamily,
            fontSize: 13,
            color: ordered ? AppStyles.primaryBlack : AppStyles.textGray,
            fontWeight: node == selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
        maxLines: 1,
        ellipsis: '...',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: ArcDiagram.nameWidth);
      label.paint(
        canvas,
        Offset(
          center - ArcDiagram.nameWidth / 2,
          _rowY(node) - label.height / 2,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(ArcDiagramPainter oldDelegate) =>
      oldDelegate.graph != graph ||
      oldDelegate.pairs != pairs ||
      oldDelegate.selected != selected;
}
