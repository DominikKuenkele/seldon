import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';

class EmptyState extends StatelessWidget {
  final Widget graphic;
  final String text;

  EmptyState({required IconData icon, required this.text, super.key})
    : graphic = Icon(icon, size: 72, color: AppStyles.lineGray);

  const EmptyState.graphic({
    required this.graphic,
    required this.text,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          graphic,
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, color: AppStyles.textGray),
          ),
        ],
      ),
    );
  }
}
