import 'package:material_ui/material_ui.dart';

class AppStyles {
  static const Color primaryBlack = Colors.black;
  static const Color backgroundWhite = Colors.white;
  static const Color lightGray = Color(0xFFF9F9F9);
  static const Color borderGray = Color(0xFFEEEEEE);
  static const Color errorRed = Colors.red;

  // The logo's colours, as in assets/branding/seldon-icon-light.svg.
  static const Color brandAmber = Color(0xFFF8B42A);
  static const Color brandAmberDeep = Color(0xFFF09A1E);
  static const Color brandCoral = Color(0xFFFF7E65);
  static const Color brandPink = Color(0xFFF7537F);
  static const Color brandTeal = Color(0xFF3DC7BD);
  static const Color brandTealDeep = Color(0xFF22A9A8);

  static const double pillButtonRadius = 34.0;
  static const double sheetRadius = 16.0;
  static const double fabSize = 80.0;
  static const double iconSize = 18.0;
  static const double largeIconSize = 26.0;

  static const double spacingSmall = 8.0;
  static const double spacingMedium = 12.0;
  static const double spacingLarge = 20.0;

  static const TextStyle titleStyle = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w600,
    color: primaryBlack,
  );

  static const TextStyle bodyStyle = TextStyle(
    fontSize: 18,
    color: primaryBlack,
  );

  static const TextStyle buttonLabelStyle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w500,
    color: primaryBlack,
  );

  static const TextStyle sheetTitleStyle = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w600,
  );

  static BoxDecoration get pillButtonDecoration => BoxDecoration(
    color: lightGray,
    borderRadius: BorderRadius.circular(pillButtonRadius),
  );

  static BoxDecoration get sheetDecoration => const BoxDecoration(
    color: backgroundWhite,
    borderRadius: BorderRadius.vertical(top: Radius.circular(sheetRadius)),
  );

  static BoxDecoration get fabDecoration => BoxDecoration(
    color: primaryBlack,
    borderRadius: BorderRadius.circular(pillButtonRadius),
    boxShadow: [
      BoxShadow(color: backgroundWhite.withValues(alpha: 1.0), spreadRadius: 4),
    ],
  );
}
