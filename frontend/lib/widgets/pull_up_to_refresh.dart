import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// [child] must be a reversed scrollable using [physics].
class PullUpToRefresh extends StatefulWidget {
  final Future<void> Function() onRefresh;
  final Widget child;

  const PullUpToRefresh({
    required this.onRefresh,
    required this.child,
    super.key,
  });

  static const physics = AlwaysScrollableScrollPhysics(
    parent: ClampingScrollPhysics(),
  );

  @override
  State<PullUpToRefresh> createState() => _PullUpToRefreshState();
}

class _PullUpToRefreshState extends State<PullUpToRefresh> {
  static const _triggerDistance = 80.0;

  double _pull = 0;
  bool _refreshing = false;

  bool _onScroll(ScrollNotification notification) {
    if (_refreshing || notification.metrics.axisDirection != AxisDirection.up) {
      return false;
    }
    if (notification is OverscrollNotification &&
        notification.dragDetails != null &&
        notification.overscroll < 0) {
      setState(
        () => _pull = math.min(
          _pull - notification.overscroll,
          _triggerDistance * 1.5,
        ),
      );
    } else if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null &&
        _pull > 0) {
      setState(
        () => _pull = math.max(0, _pull - (notification.scrollDelta ?? 0)),
      );
    } else if (notification is ScrollEndNotification && _pull > 0) {
      if (_pull >= _triggerDistance) {
        _refresh();
      } else {
        setState(() => _pull = 0);
      }
    }
    return false;
  }

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        setState(() {
          _refreshing = false;
          _pull = 0;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = _refreshing ? 1.0 : _pull / _triggerDistance;
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: widget.child,
        ),
        if (progress > 0)
          Positioned(
            left: 0,
            right: 0,
            bottom: 8 + math.min(progress, 1) * 24,
            child: Center(
              child: Opacity(
                opacity: math.min(progress, 1),
                child: Material(
                  elevation: 2,
                  shape: const CircleBorder(),
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.black,
                        value: _refreshing ? null : math.min(progress, 1),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
