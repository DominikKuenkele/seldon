import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';

/// A 6-digit code on a number pad; where a recovery code is accepted too, a
/// link switches to the full keyboard, since those contain letters.
class CodeField extends StatefulWidget {
  final TextEditingController controller;
  final InputDecoration decoration;
  final bool acceptsRecoveryCode;
  final bool autofocus;
  final TextStyle? style;
  final TextAlign textAlign;
  final ValueChanged<String>? onSubmitted;

  const CodeField({
    required this.controller,
    required this.decoration,
    this.acceptsRecoveryCode = false,
    this.autofocus = false,
    this.style,
    this.textAlign = TextAlign.start,
    this.onSubmitted,
    super.key,
  });

  @override
  State<CodeField> createState() => _CodeFieldState();
}

class _CodeFieldState extends State<CodeField> {
  final _focusNode = FocusNode();
  bool _recoveryCode = false;

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _toggleRecoveryCode() {
    widget.controller.clear();
    setState(() => _recoveryCode = !_recoveryCode);
    // The keyboard type only changes when the field gains focus again.
    _focusNode.unfocus();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _focusNode.requestFocus(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: widget.controller,
          focusNode: _focusNode,
          autofocus: widget.autofocus,
          decoration: widget.decoration,
          style: widget.style,
          textAlign: widget.textAlign,
          keyboardType: _recoveryCode
              ? TextInputType.visiblePassword
              : TextInputType.number,
          inputFormatters: _recoveryCode
              ? null
              : [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
          autocorrect: false,
          enableSuggestions: false,
          autofillHints: _recoveryCode
              ? null
              : const [AutofillHints.oneTimeCode],
          onSubmitted: widget.onSubmitted,
        ),
        if (widget.acceptsRecoveryCode)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _toggleRecoveryCode,
              child: Text(
                _recoveryCode
                    ? l10n.authUseAuthenticatorCode
                    : l10n.authUseRecoveryCode,
              ),
            ),
          ),
      ],
    );
  }
}
