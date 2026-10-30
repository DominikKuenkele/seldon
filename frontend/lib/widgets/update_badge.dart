import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';
import '../l10n/l10n.dart';
import '../services/app_update.dart';

class UpdateBadge extends StatelessWidget {
  final Widget child;

  const UpdateBadge({required this.child, super.key});

  static const dotKey = Key('update-dot');
  static const _dotSize = 7.0;
  static const _dotGap = 3.0;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: AppUpdateService(),
    builder: (context, update, _) => switch (update) {
      AppUpdate.none => child,
      AppUpdate.recommended => Stack(
        clipBehavior: Clip.none,
        children: [
          child,
          const Positioned(
            right: -_dotSize - _dotGap,
            top: 2,
            child: SizedBox.square(
              key: UpdateBadge.dotKey,
              dimension: _dotSize,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppStyles.primaryBlack,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ],
      ),
      AppUpdate.required => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          child,
          Text(
            context.l10n.updateRequired,
            style: const TextStyle(fontSize: 13, color: AppStyles.danger),
          ),
        ],
      ),
    },
  );
}
