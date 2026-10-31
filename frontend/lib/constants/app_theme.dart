import 'package:material_ui/material_ui.dart';

import 'app_styles.dart';

final appTheme = ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: Colors.black,
    dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
    primary: Colors.black,
    secondary: Colors.black87,
    surface: Colors.white,
  ),
  useMaterial3: true,
  fontFamily: AppStyles.fontFamily,
  textTheme: const TextTheme(
    bodyLarge: TextStyle(fontSize: 18, color: Colors.black),
    bodyMedium: TextStyle(fontSize: 16, color: Colors.black),
    bodySmall: TextStyle(fontSize: 14, color: Colors.black),
    labelLarge: TextStyle(fontSize: 16, color: Colors.black),
    labelMedium: TextStyle(fontSize: 14, color: Colors.black),
    titleLarge: TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.w600,
      color: Colors.black,
    ),
    titleMedium: TextStyle(fontSize: 18, color: Colors.black),
  ),
  scaffoldBackgroundColor: Colors.white,
  inputDecorationTheme: AppStyles.inputDecorationTheme,
  dialogTheme: const DialogThemeData(backgroundColor: Colors.white),
  filledButtonTheme: AppStyles.filledButtonTheme,
  outlinedButtonTheme: AppStyles.outlinedButtonTheme,
  appBarTheme: const AppBarTheme(
    backgroundColor: Colors.white,
    foregroundColor: Colors.black,
    elevation: 0,
  ),
);
