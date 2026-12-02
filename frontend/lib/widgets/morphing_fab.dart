import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';
import '../l10n/l10n.dart';
import 'pill_input.dart';

class MorphingFab extends StatelessWidget {
  final bool isExpanded;
  final Animation<double> animation;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onTap;
  final VoidCallback onSubmit;

  static const expandedHeight = 64.0;

  const MorphingFab({
    required this.isExpanded,
    required this.animation,
    required this.controller,
    required this.focusNode,
    required this.onTap,
    required this.onSubmit,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final screenWidth = MediaQuery.of(context).size.width;
        final expandedWidth = screenWidth - 2 * AppStyles.spacingLarge;
        final width = 86 + (expandedWidth - 86) * animation.value;
        final collapsedSize = 86.0;
        final innerHeight =
            collapsedSize + (expandedHeight - collapsedSize) * animation.value;
        final radius = innerHeight / 2;

        return SizedBox(
          height: collapsedSize,
          child: Center(
            child: Container(
              width: width,
              height: innerHeight,
              decoration: BoxDecoration(
                color: isExpanded ? Colors.white : Colors.black,
                border: Border.all(
                  color: isExpanded ? Colors.black : Colors.white,
                  width: isExpanded ? 2 : 8,
                ),
                borderRadius: BorderRadius.circular(radius),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildHiddenWhenCollapsed(context, width),
                  if (!isExpanded) _buildPlusButton(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // Stays mounted while collapsed: iOS Safari only opens the keyboard when the
  // DOM input is focused synchronously inside the tap, so the field must
  // already exist when the plus is pressed.
  Widget _buildHiddenWhenCollapsed(BuildContext context, double width) {
    final fieldWidth = math.max(width - 16, 160.0);
    return ExcludeSemantics(
      excluding: !isExpanded,
      child: IgnorePointer(
        ignoring: !isExpanded,
        child: Opacity(
          opacity: isExpanded ? 1 : 0,
          child: OverflowBox(
            alignment: Alignment.centerLeft,
            minWidth: fieldWidth,
            maxWidth: fieldWidth,
            child: PillInput(
              controller: controller,
              focusNode: focusNode,
              hint: context.l10n.addItemHint,
              confirmLabel: context.l10n.add,
              onSubmit: onSubmit,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlusButton() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: const Center(
        child: Text(
          '+',
          style: TextStyle(
            color: Colors.white,
            fontSize: 32,
            fontWeight: FontWeight.w300,
          ),
        ),
      ),
    );
  }
}
