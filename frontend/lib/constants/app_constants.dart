class AppConstants {
  // API Configuration
  // Production: https://shopping.dominik-kuenkele.de:5050
  // Local dev: http://192.168.178.22:3000
  static const String apiBaseUrl = 'http://192.168.178.22:3000';

  // UI Configuration
  static const double maxContentWidth = 900.0;
  static const int maxSearchSuggestions = 5;
  static const Duration consumeItemDelay = Duration(milliseconds: 1500);
  static const Duration snackBarDuration = Duration(seconds: 2);
}
