class AppConstants {
  static const String appName = 'Seldon';

  static const String legalese =
      '© 2026 Dominik Künkele\nLicensed under MIT OR Apache-2.0';

  static const String sourceCodeUrl =
      'https://gitlab.dominik-kuenkele.de/Dominik/seldon';
  static const String releasesUrl = '$sourceCodeUrl/-/releases';

  /// The backend rejects longer basket, shop and item names.
  static const int maxNameLength = 200;
  static const int maxAmountLength = 20;
  static const int maxEmailLength = 254;

  static const double maxContentWidth = 900.0;
  static const int maxSearchSuggestions = 5;
  static const Duration consumeItemDelay = Duration(milliseconds: 1500);
  static const Duration snackBarDuration = Duration(seconds: 2);
  static const Duration locationCheckInterval = Duration(seconds: 60);
}
