import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';
import '../l10n/l10n.dart';
import 'context_button.dart';
import 'morphing_fab.dart';

class BottomActionBar extends StatelessWidget {
  final String basketLabel;
  final String shopLabel;
  final bool isFabExpanded;
  final Animation<double> fabAnimation;
  final TextEditingController textController;
  final FocusNode focusNode;
  final VoidCallback onBasketTap;
  final VoidCallback onShopTap;
  final VoidCallback onFabTap;
  final VoidCallback onFabSubmit;
  final bool compact;
  final int selectedCount;
  final VoidCallback? onCancelSelection;
  final VoidCallback? onMoveSelection;
  final VoidCallback? onDeleteSelection;
  final Key? basketKey;
  final Key? shopKey;
  final Key? fabKey;

  static const _height = 86.0;
  // The add button sits over the pills' inner ends; their text stops before it.
  static const _pillInnerPadding = _height / 2 - AppStyles.spacingSmall / 2;

  static double _bottomGap(bool compact) => compact ? 4 : 24;

  static double inputCenterFromBottom(
    BuildContext context, {
    required bool compact,
  }) =>
      _bottomGap(compact) +
      MediaQuery.of(context).viewPadding.bottom +
      _height / 2;

  const BottomActionBar({
    required this.basketLabel,
    required this.shopLabel,
    required this.isFabExpanded,
    required this.fabAnimation,
    required this.textController,
    required this.focusNode,
    required this.onBasketTap,
    required this.onShopTap,
    required this.onFabTap,
    required this.onFabSubmit,
    this.compact = false,
    this.selectedCount = 0,
    this.onCancelSelection,
    this.onMoveSelection,
    this.onDeleteSelection,
    this.basketKey,
    this.shopKey,
    this.fabKey,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).viewPadding.bottom;

    return Container(
      padding: EdgeInsets.only(
        left: AppStyles.spacingLarge,
        right: AppStyles.spacingLarge,
        bottom: _bottomGap(compact) + bottomPadding,
        top: compact ? 4 : AppStyles.spacingLarge,
      ),
      child: SizedBox(
        height: _height,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: selectedCount > 0
              ? _buildSelectionBar(context)
              : _buildPills(),
        ),
      ),
    );
  }

  Widget _buildSelectionBar(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      key: const ValueKey('selection-bar'),
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.only(left: 8, right: 12),
        decoration: AppStyles.pillButtonDecoration,
        child: Row(
          children: [
            IconButton(
              tooltip: l10n.cancelSelection,
              onPressed: onCancelSelection,
              icon: const Icon(Icons.close, color: AppStyles.primaryBlack),
            ),
            Expanded(
              child: Text(
                l10n.itemsSelected(selectedCount),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            FloatingActionButton.small(
              heroTag: 'delete-selection',
              elevation: 0,
              backgroundColor: AppStyles.danger.withValues(alpha: 0.12),
              foregroundColor: AppStyles.danger,
              tooltip: l10n.delete,
              onPressed: onDeleteSelection,
              child: const Icon(Icons.delete_outline),
            ),
            FloatingActionButton.small(
              heroTag: 'move-selection',
              elevation: 0,
              backgroundColor: AppStyles.primaryBlack,
              foregroundColor: Colors.white,
              tooltip: l10n.move,
              onPressed: onMoveSelection,
              child: const Icon(Icons.drive_file_move_outlined),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPills() {
    return Stack(
      key: const ValueKey('pills'),
      children: [
        Center(
          child: Row(
            children: [
              ContextButton(
                key: basketKey,
                label: basketLabel,
                icon: Icons.shopping_basket,
                onTap: onBasketTap,
                innerPadding: _pillInnerPadding,
              ),
              const SizedBox(width: AppStyles.spacingSmall),
              ContextButton(
                key: shopKey,
                label: shopLabel,
                icon: Icons.store,
                onTap: onShopTap,
                iconOnLeft: false,
                innerPadding: _pillInnerPadding,
              ),
            ],
          ),
        ),
        Center(
          child: MorphingFab(
            key: fabKey,
            isExpanded: isFabExpanded,
            animation: fabAnimation,
            controller: textController,
            focusNode: focusNode,
            onTap: onFabTap,
            onSubmit: onFabSubmit,
          ),
        ),
      ],
    );
  }
}
