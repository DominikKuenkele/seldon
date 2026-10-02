import 'package:material_ui/material_ui.dart';

import '../constants/app_constants.dart';

/// Tall sheets stop below the status bar, so their title never sits under the
/// camera.
Future<T?> showAppSheet<T>(BuildContext context, WidgetBuilder builder) {
  final media = MediaQuery.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    constraints: BoxConstraints(
      maxWidth: AppConstants.maxContentWidth,
      maxHeight: media.size.height - media.viewPadding.top,
    ),
    builder: builder,
  );
}
