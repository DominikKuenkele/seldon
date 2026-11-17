import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/basket.dart';
import '../constants/app_styles.dart';
import 'amount_pill.dart';

class ShoppingItemCard extends StatelessWidget {
  final BasketItem item;
  final bool isConsumed;
  final bool isSliding;
  final bool isDeleting;
  final VoidCallback onConsume;
  final VoidCallback onDelete;
  final VoidCallback onSwipeDelete;
  final VoidCallback? onEdit;
  final bool selecting;
  final bool isSelected;
  final VoidCallback? onToggleSelection;

  final String? debugCaption;
  final bool hasBottomBorder;

  const ShoppingItemCard({
    required this.item,
    required this.isConsumed,
    required this.isSliding,
    required this.isDeleting,
    required this.onConsume,
    required this.onDelete,
    required this.onSwipeDelete,
    this.onEdit,
    this.selecting = false,
    this.isSelected = false,
    this.onToggleSelection,
    this.debugCaption,
    this.hasBottomBorder = true,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: ValueKey(item.itemId),
      direction: selecting
          ? DismissDirection.none
          : DismissDirection.horizontal,
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.endToStart) {
          if (!isConsumed && !isSliding && !isDeleting) {
            onConsume();
          }
          return false;
        } else if (direction == DismissDirection.startToEnd) {
          return !isDeleting && !isSliding;
        }
        return false;
      },
      onDismissed: (direction) {
        if (direction == DismissDirection.startToEnd) {
          onSwipeDelete();
        }
      },
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        color: AppStyles.danger.withValues(alpha: 0.2),
        child: const Icon(Icons.delete, color: AppStyles.danger, size: 32),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: Colors.green.withValues(alpha: 0.2),
        child: const Icon(Icons.check, color: Colors.green, size: 32),
      ),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 300),
        opacity: isSliding || isDeleting ? 0.0 : 1.0,
        child: AnimatedSlide(
          duration: const Duration(milliseconds: 300),
          offset: isSliding
              ? const Offset(-1, 0)
              : (isDeleting ? const Offset(1, 0) : Offset.zero),
          child: GestureDetector(
            onLongPress: selecting ? null : onToggleSelection,
            child: _buildRow(context),
          ),
        ),
      ),
    );
  }

  Widget _buildRow(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: isSelected ? AppStyles.brandTeal.withValues(alpha: 0.12) : null,
        border: Border(
          bottom: hasBottomBorder
              ? const BorderSide(color: AppStyles.lineGray, width: 1)
              : BorderSide.none,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(left: 8, right: 20),
        child: Row(
          children: [
            if (!selecting)
              _buildCheckbox()
            else if (onToggleSelection != null)
              _buildSelectionMarker()
            else
              const SizedBox(width: 48),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: selecting ? onToggleSelection : onEdit,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (item.recommended) ...[
                            Icon(
                              Icons.auto_awesome,
                              size: 16,
                              color: AppStyles.textGray,
                              semanticLabel: context.l10n.recommended,
                            ),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: Text(
                              item.name,
                              style: TextStyle(
                                fontSize: 18,
                                color: item.recommended
                                    ? AppStyles.textGray
                                    : Colors.black,
                                decoration: isConsumed
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                          ),
                          if (item.amount.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            AmountPill(item.amount),
                          ],
                        ],
                      ),
                      if (debugCaption != null)
                        Text(
                          debugCaption!,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: AppStyles.textGray,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Visibility(
              visible: !selecting,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: _buildDeleteButton(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectionMarker() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onToggleSelection,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        child: Container(
          key: const ValueKey('selection-marker'),
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.black, width: 2),
          ),
          child: isSelected
              ? const SizedBox.square(
                  dimension: 10,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black,
                      shape: BoxShape.circle,
                    ),
                  ),
                )
              : null,
        ),
      ),
    );
  }

  Widget _buildCheckbox() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onConsume,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: item.recommended
                ? Border.all(color: AppStyles.textGray, width: 1.5)
                : Border.all(color: Colors.black, width: 2),
            color: isConsumed ? Colors.black : Colors.transparent,
          ),
          child: isConsumed
              ? const Icon(Icons.check, size: 14, color: Colors.white)
              : null,
        ),
      ),
    );
  }

  Widget _buildDeleteButton() {
    return GestureDetector(
      onTap: onDelete,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          child: Text(
            '×',
            style: TextStyle(fontSize: 24, color: AppStyles.textGray),
          ),
        ),
      ),
    );
  }
}
