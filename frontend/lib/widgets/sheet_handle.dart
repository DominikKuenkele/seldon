import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';

class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12, bottom: 16),
      width: 40,
      height: 4,
      decoration: BoxDecoration(
        color: AppStyles.lineGray,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
