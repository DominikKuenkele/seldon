import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';
import '../models/item_entry.dart';

class AmountPill extends StatelessWidget {
  static const background = AppStyles.tagGray;

  final String amount;

  const AmountPill(this.amount, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(amount, style: const TextStyle(fontSize: 15)),
    );
  }
}

class AmountHighlightingController extends TextEditingController {
  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final match = ItemEntry.amountPattern.firstMatch(text);
    if (match == null) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    return TextSpan(
      style: style,
      children: [
        TextSpan(text: text.substring(0, match.start)),
        TextSpan(
          text: match.group(0),
          style: const TextStyle(backgroundColor: AmountPill.background),
        ),
        TextSpan(text: text.substring(match.end)),
      ],
    );
  }
}
