import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';

import '../l10n/l10n.dart';
import 'pen_doodle.dart';

class CoachStep {
  final GlobalKey target;
  final String title;
  final String text;
  final Color color;
  final bool circle;
  final GlobalKey? avoid;
  final VoidCallback? onShow;

  const CoachStep(
    this.target,
    this.title,
    this.text,
    this.color, {
    this.circle = false,
    this.avoid,
    this.onShow,
  });
}

class CoachMarks extends StatefulWidget {
  final List<CoachStep> steps;
  final VoidCallback onDone;

  const CoachMarks({required this.steps, required this.onDone, super.key});

  @override
  State<CoachMarks> createState() => _CoachMarksState();
}

class _CoachMarksState extends State<CoachMarks>
    with SingleTickerProviderStateMixin {
  static const _sideMargin = 36.0;
  static const _maxTextWidth = 320.0;
  static const _maxWideTextWidth = 480.0;

  late final AnimationController _draw = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );
  int _index = 0;
  int _shownIndex = -1;
  Rect? _target;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
  }

  /// The targets can move after the first frame (late insets, pills resizing as
  /// names load), so they're measured again after every frame while shown.
  void _follow() {
    if (!mounted || _done) return;
    _measure();
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
  }

  @override
  void dispose() {
    _draw.dispose();
    super.dispose();
  }

  Rect? _rectOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    final layer = context.findRenderObject();
    if (box is! RenderBox ||
        layer is! RenderBox ||
        !box.attached ||
        !box.hasSize ||
        !layer.hasSize) {
      return null;
    }
    return box.localToGlobal(Offset.zero, ancestor: layer) & box.size;
  }

  Rect? _targetRect(CoachStep step) {
    var rect = _rectOf(step.target);
    if (rect == null) return null;
    // The FAB's box spans the whole bar; only its round button matters.
    if (step.circle) {
      return Rect.fromCircle(
        center: rect.center,
        radius: rect.shortestSide / 2,
      );
    }
    final avoid = step.avoid == null ? null : _rectOf(step.avoid!);
    if (avoid != null && avoid.overlaps(rect)) {
      final round = Rect.fromCircle(
        center: avoid.center,
        radius: avoid.shortestSide / 2,
      );
      rect = rect.center.dx < round.center.dx
          ? Rect.fromLTRB(rect.left, rect.top, round.left, rect.bottom)
          : Rect.fromLTRB(round.right, rect.top, rect.right, rect.bottom);
    }
    return rect;
  }

  void _measure() {
    if (!mounted || _done) return;
    if (_shownIndex != _index) {
      _shownIndex = _index;
      widget.steps[_index].onShow?.call();
    }
    var index = _index;
    Rect? target;
    while (index < widget.steps.length) {
      target = _targetRect(widget.steps[index]);
      if (target != null) break;
      index++;
    }
    if (target == null) return _finish();
    if (index == _index && target == _target) return;
    final restart = index != _index || _target == null;
    setState(() {
      _index = index;
      _target = target;
    });
    if (restart) _draw.forward(from: 0);
  }

  void _next() {
    if (_index >= widget.steps.length - 1) return _finish();
    _index++;
    _target = null;
    _measure();
  }

  void _finish() {
    if (_done) return;
    _done = true;
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final target = _target;
    final step = widget.steps[_index];
    final l10n = context.l10n;
    final isLast = _index == widget.steps.length - 1;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _finish();
      },
      child: Material(
        type: MaterialType.transparency,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _next,
          onVerticalDragUpdate: isLast
              ? (details) {
                  if (details.delta.dy > 0) _finish();
                }
              : null,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final area = constraints.biggest;
              if (target == null) return const SizedBox.expand();
              final layout = _TextLayout.around(target, area, _textWidth(area));
              return Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: PenDoodle(
                        target: target,
                        arrowFrom: layout.arrowFrom,
                        circle: step.circle,
                        color: step.color,
                        progress: _draw,
                      ),
                    ),
                  ),
                  Positioned(
                    left: layout.left,
                    width: layout.width,
                    top: layout.top,
                    bottom: layout.bottom,
                    child: FadeTransition(
                      opacity: CurvedAnimation(
                        parent: _draw,
                        curve: const Interval(0, 0.5),
                      ),
                      child: _buildText(step, layout, isLast, l10n),
                    ),
                  ),
                  if (!isLast)
                    Positioned(
                      right: 12,
                      top: layout.skipTop,
                      child: TextButton(
                        onPressed: _finish,
                        child: Text(
                          l10n.tutorialSkip,
                          style: TextStyle(
                            fontSize: 15,
                            color: AppStyles.textGray,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  double _textWidth(Size area) {
    final max = area.width > area.height ? _maxWideTextWidth : _maxTextWidth;
    return math.min(max, area.width - 2 * _sideMargin);
  }

  Widget _buildText(
    CoachStep step,
    _TextLayout layout,
    bool isLast,
    AppLocalizations l10n,
  ) {
    return Align(
      alignment: layout.textAbove ? Alignment.bottomLeft : Alignment.topLeft,
      child: SingleChildScrollView(
        reverse: layout.textAbove,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                for (var i = 0; i < widget.steps.length; i++)
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    width: i == _index ? 22 : 8,
                    height: 4,
                    decoration: BoxDecoration(
                      color: i == _index ? step.color : const Color(0xFFDDDDDD),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              step.title,
              style: const TextStyle(fontSize: 28, height: 1.15),
            ),
            const SizedBox(height: 8),
            Text(
              step.text,
              style: const TextStyle(
                fontSize: 17,
                height: 1.45,
                color: Color(0xFF333333),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isLast ? l10n.tutorialDone : l10n.tutorialTapHint,
              style: TextStyle(fontSize: 13, color: AppStyles.textGray),
            ),
          ],
        ),
      ),
    );
  }
}

class _TextLayout {
  final double left;
  final double width;
  final double? top;
  final double? bottom;
  final bool textAbove;
  final Offset arrowFrom;
  final double skipTop;

  const _TextLayout({
    required this.left,
    required this.width,
    required this.top,
    required this.bottom,
    required this.textAbove,
    required this.arrowFrom,
    required this.skipTop,
  });

  factory _TextLayout.around(Rect target, Size area, double width) {
    final left = (area.width - width) / 2;
    final arrowLength = (area.height * 0.12).clamp(48.0, 100.0);
    final textAbove = target.center.dy > area.height / 2;
    final arrowX = (target.center.dx - 64).clamp(left + 28, left + width - 68);
    if (textAbove) {
      final textBottom = target.top - arrowLength;
      return _TextLayout(
        left: left,
        width: width,
        top: 56,
        bottom: area.height - textBottom,
        textAbove: true,
        arrowFrom: Offset(arrowX, textBottom + 12),
        skipTop: 4,
      );
    }
    final textTop = target.bottom + arrowLength;
    return _TextLayout(
      left: left,
      width: width,
      top: textTop,
      bottom: 16,
      textAbove: false,
      arrowFrom: Offset(arrowX, textTop - 12),
      skipTop: area.height - 56,
    );
  }
}
