import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_constants.dart';

class PillInput extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hint;
  final String confirmLabel;
  final VoidCallback onSubmit;
  final TapRegionCallback? onTapOutside;
  final bool autofocus;
  final TextCapitalization textCapitalization;

  const PillInput({
    required this.controller,
    required this.hint,
    required this.confirmLabel,
    required this.onSubmit,
    this.focusNode,
    this.onTapOutside,
    this.autofocus = false,
    this.textCapitalization = TextCapitalization.none,
    super.key,
  });

  // The check button sits in the field's tap region, so tapping it doesn't
  // count as tapping outside.
  @override
  Widget build(BuildContext context) {
    return TextFieldTapRegion(
      child: Padding(
        padding: const EdgeInsets.only(left: 20, right: 4),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                autofocus: autofocus,
                textCapitalization: textCapitalization,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(AppConstants.maxNameLength),
                ],
                style: const TextStyle(color: Colors.black),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintText: hint,
                  hintStyle: const TextStyle(color: Colors.black54),
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
                onTapOutside: onTapOutside,
                onSubmitted: (_) => onSubmit(),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.check, color: Colors.black),
              tooltip: confirmLabel,
              onPressed: onSubmit,
            ),
          ],
        ),
      ),
    );
  }
}
