import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';
import '../l10n/l10n.dart';
import 'toast.dart';

/// Drawn upwards from the input field, so the shop's first item is at the bottom and
/// the items without a learned position end up above the divider.
class ShopOrderedList extends StatelessWidget {
  final int itemCount;
  final int sortedCount;
  final Widget Function(BuildContext context, int index, bool aboveDivider)
  itemBuilder;
  final ScrollPhysics? physics;
  final EdgeInsetsGeometry? padding;

  const ShopOrderedList({
    required this.itemCount,
    required this.sortedCount,
    required this.itemBuilder,
    this.physics,
    this.padding,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final divided = sortedCount > 0 && sortedCount < itemCount;
    return ListView.builder(
      padding: padding,
      reverse: true,
      physics: physics,
      itemCount: itemCount + (divided ? 1 : 0),
      itemBuilder: (context, index) {
        if (divided && index == sortedCount) return const UnsortedDivider();
        return itemBuilder(
          context,
          divided && index > sortedCount ? index - 1 : index,
          divided && index == sortedCount + 1,
        );
      },
    );
  }
}

class UnsortedDivider extends StatelessWidget {
  const UnsortedDivider({super.key});

  @override
  Widget build(BuildContext context) {
    const line = Expanded(
      child: Divider(height: 1, thickness: 1, color: AppStyles.lineGray),
    );
    final arrow = WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      // A text line's middle sits below its capitals', so the arrow is lifted to theirs.
      child: Transform.translate(
        offset: Offset(0, -1.75),
        child: Icon(Icons.arrow_upward, size: 12, color: AppStyles.textGray),
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showToast(context, context.l10n.unsortedExplanation),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppStyles.spacingLarge,
          vertical: AppStyles.spacingSmall,
        ),
        child: Row(
          children: [
            line,
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppStyles.spacingSmall,
              ),
              child: Text.rich(
                TextSpan(
                  children: [
                    arrow,
                    TextSpan(text: ' ${context.l10n.unsortedLabel} '),
                    arrow,
                  ],
                ),
                style: const TextStyle(fontSize: 12, color: AppStyles.textGray),
              ),
            ),
            line,
          ],
        ),
      ),
    );
  }
}
