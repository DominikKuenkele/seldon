import 'package:material_ui/material_ui.dart';

import '../models/item.dart';
import 'morphing_fab.dart';
import '../constants/app_styles.dart';

class SearchSuggestions extends StatelessWidget {
  final List<Item> items;
  final double availableHeight;
  final void Function(String name) onSelect;
  final void Function(String id) onDelete;

  const SearchSuggestions({
    required this.items,
    required this.availableHeight,
    required this.onSelect,
    required this.onDelete,
    super.key,
  });

  static const _maxHeight = 300.0;

  @override
  Widget build(BuildContext context) {
    const radius = MorphingFab.expandedHeight / 2;
    return TextFieldTapRegion(
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: radius),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(radius),
              ),
              child: ColoredBox(
                color: Colors.white,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: availableHeight.clamp(0, _maxHeight),
                  ),
                  child: ListView.builder(
                    padding: EdgeInsets.zero,
                    shrinkWrap: true,
                    reverse: true,
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return Dismissible(
                        key: ValueKey(item.id),
                        direction: DismissDirection.startToEnd,
                        onDismissed: (direction) => onDelete(item.id),
                        background: Container(
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.only(left: 20),
                          color: AppStyles.danger.withValues(alpha: 0.2),
                          child: const Icon(
                            Icons.delete,
                            color: AppStyles.danger,
                            size: 24,
                          ),
                        ),
                        child: InkWell(
                          onTapDown: (_) => onSelect(item.name),
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 16,
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.search,
                                      size: 20,
                                      color: AppStyles.textGray,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        item.name,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          color: Colors.black,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (index > 0)
                                const Divider(
                                  height: 1,
                                  thickness: 1,
                                  color: AppStyles.lineGray,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          const Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _OpenBottomOutline(radius)),
            ),
          ),
        ],
      ),
    );
  }
}

/// The input field below draws the bottom edge; the sides run down to the
/// middle of its rounded ends.
class _OpenBottomOutline extends CustomPainter {
  final double radius;

  const _OpenBottomOutline(this.radius);

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 1.0;
    final arc = Radius.circular(radius - inset);
    final path = Path()
      ..moveTo(inset, size.height)
      ..lineTo(inset, radius)
      ..arcToPoint(Offset(radius, inset), radius: arc)
      ..lineTo(size.width - radius, inset)
      ..arcToPoint(Offset(size.width - inset, radius), radius: arc)
      ..lineTo(size.width - inset, size.height);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * inset
        ..color = Colors.black,
    );
  }

  @override
  bool shouldRepaint(_OpenBottomOutline oldDelegate) =>
      oldDelegate.radius != radius;
}
