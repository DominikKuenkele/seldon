import 'package:material_ui/material_ui.dart';

class VerticalSwipeDetector extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onSwipeDown;
  final VoidCallback? onSwipeUp;
  final HitTestBehavior? behavior;

  const VerticalSwipeDetector({
    required this.child,
    this.onTap,
    this.onSwipeDown,
    this.onSwipeUp,
    this.behavior,
    super.key,
  });

  @override
  State<VerticalSwipeDetector> createState() => _VerticalSwipeDetectorState();
}

class _VerticalSwipeDetectorState extends State<VerticalSwipeDetector> {
  static const _minDistance = 24.0;
  static const _minVelocity = 300.0;

  double _distance = 0;

  void _onEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (_distance > _minDistance || velocity > _minVelocity) {
      widget.onSwipeDown?.call();
    } else if (_distance < -_minDistance || velocity < -_minVelocity) {
      widget.onSwipeUp?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: widget.behavior,
      onTap: widget.onTap,
      onVerticalDragStart: (_) => _distance = 0,
      onVerticalDragUpdate: (details) => _distance += details.primaryDelta ?? 0,
      onVerticalDragEnd: _onEnd,
      child: widget.child,
    );
  }
}
