import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';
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
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).viewPadding.bottom;

    return Container(
      padding: EdgeInsets.only(
        left: AppStyles.spacingLarge,
        right: AppStyles.spacingLarge,
        bottom: 24 + bottomPadding,
        top: AppStyles.spacingLarge,
      ),
      child: SizedBox(
        height: 86,
        child: Stack(
          children: [
            Center(
              child: Row(
                children: [
                  ContextButton(
                    label: basketLabel,
                    icon: Icons.shopping_basket,
                    onTap: onBasketTap,
                  ),
                  const SizedBox(width: AppStyles.spacingSmall),
                  ContextButton(
                    label: shopLabel,
                    icon: Icons.store,
                    onTap: onShopTap,
                    iconOnLeft: false,
                  ),
                ],
              ),
            ),
            Center(
              child: MorphingFab(
                isExpanded: isFabExpanded,
                animation: fabAnimation,
                controller: textController,
                focusNode: focusNode,
                onTap: onFabTap,
                onSubmit: onFabSubmit,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
