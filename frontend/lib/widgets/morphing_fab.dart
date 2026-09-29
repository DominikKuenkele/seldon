import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_constants.dart';
import '../constants/app_styles.dart';
import '../l10n/l10n.dart';

class MorphingFab extends StatelessWidget {
  final bool isExpanded;
  final Animation<double> animation;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onTap;
  final VoidCallback onSubmit;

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
        final expandedHeight = 64.0;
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
              child: isExpanded ? _buildTextField(context) : _buildPlusButton(),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTextField(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Center(
        child: TextField(
          controller: controller,
          focusNode: focusNode,
          inputFormatters: [
            LengthLimitingTextInputFormatter(AppConstants.maxNameLength),
          ],
          style: const TextStyle(color: Colors.black),
          decoration: InputDecoration(
            border: InputBorder.none,
            hintText: context.l10n.addItemHint,
            hintStyle: TextStyle(color: Colors.black54),
            isDense: true,
            contentPadding: EdgeInsets.zero,
          ),
          onSubmitted: (_) => onSubmit(),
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
