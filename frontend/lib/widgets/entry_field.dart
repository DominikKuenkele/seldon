import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_constants.dart';

class EntryField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String confirmLabel;
  final VoidCallback onSubmit;
  final TapRegionCallback? onTapOutside;
  final FocusNode? focusNode;
  final bool autofocus;
  final TextCapitalization textCapitalization;
  final TextInputType? keyboardType;

  const EntryField({
    required this.controller,
    required this.label,
    required this.confirmLabel,
    required this.onSubmit,
    this.onTapOutside,
    this.focusNode,
    this.autofocus = false,
    this.textCapitalization = TextCapitalization.none,
    this.keyboardType,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final email = keyboardType == TextInputType.emailAddress;
    return TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      textCapitalization: textCapitalization,
      keyboardType: keyboardType,
      autocorrect: !email,
      inputFormatters: [
        LengthLimitingTextInputFormatter(
          email ? AppConstants.maxEmailLength : AppConstants.maxNameLength,
        ),
      ],
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: IconButton(
          icon: const Icon(Icons.check),
          tooltip: confirmLabel,
          onPressed: onSubmit,
        ),
      ),
      onTapOutside: onTapOutside,
      onSubmitted: (_) => onSubmit(),
    );
  }
}
