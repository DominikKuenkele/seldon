import 'package:material_ui/material_ui.dart';

class AppStyles {
  static const Color primaryBlack = Colors.black;
  static const Color backgroundWhite = Colors.white;
  static const String fontFamily = 'Prata';

  static const Color lightGray = Color(0xFFF9F9F9);
  static const Color lineGray = Color(0xFFE0E0E0);
  static const Color tagGray = Color(0xFFEEEEEE);
  static const Color textGray = Color(0xFF616161);
  static const Color danger = Color(0xFFD32F2F);

  // The logo's colours, as in assets/branding/seldon-icon-light.svg.
  static const Color brandAmber = Color(0xFFF8B42A);
  static const Color brandAmberDeep = Color(0xFFF09A1E);
  static const Color brandCoral = Color(0xFFFF7E65);
  static const Color brandPink = Color(0xFFF7537F);
  static const Color brandTeal = Color(0xFF3DC7BD);
  static const Color brandTealDeep = Color(0xFF22A9A8);

  static const Color userLocation = Color(0xFF1A73E8);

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

  static InputDecorationTheme get inputDecorationTheme {
    OutlineInputBorder outline(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: color, width: 2),
    );
    return InputDecorationTheme(
      labelStyle: const TextStyle(color: textGray),
      border: outline(primaryBlack),
      enabledBorder: outline(lineGray),
      focusedBorder: outline(primaryBlack),
      errorBorder: outline(danger),
      focusedErrorBorder: outline(danger),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    );
  }

  static final _buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
  );

  static FilledButtonThemeData get filledButtonTheme => FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: primaryBlack,
      foregroundColor: Colors.white,
      minimumSize: const Size(64, 56),
      shape: _buttonShape,
      textStyle: const TextStyle(
        fontFamily: fontFamily,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  static OutlinedButtonThemeData get outlinedButtonTheme =>
      OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryBlack,
          side: const BorderSide(color: primaryBlack, width: 2),
          minimumSize: const Size(64, 56),
          shape: _buttonShape,
          textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 16),
        ),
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
