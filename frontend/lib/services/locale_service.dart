import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import 'auth_service.dart';

/// The account's language choice; `null` follows the device's language.
class LocaleService extends ChangeNotifier {
  static final LocaleService _instance = LocaleService._internal();
  factory LocaleService() => _instance;
  LocaleService._internal();

  final AuthService _authService = AuthService();

  String? _language;

  String? get language => _language;
  Locale? get locale => _language == null ? null : localeFromTag(_language!);

  /// The language the app displays, for `Accept-Language`.
  String get displayedLanguageTag {
    final device = PlatformDispatcher.instance.locale;
    final supported = AppLocalizations.supportedLocales.any(
      (locale) => locale.languageCode == device.languageCode,
    );
    return _language ?? (supported ? device.toLanguageTag() : 'en');
  }

  Future<void> loadCached() async {
    _language = await _authService.cachedLanguage();
  }

  void applyAccountLanguage(String? language) {
    if (language == _language) return;
    _language = language;
    notifyListeners();
  }

  /// Saved to the account, so it applies on every device. Throws an
  /// [AuthException] if that fails.
  Future<void> setLanguage(String? language) async {
    await _authService.setLanguage(language);
    applyAccountLanguage(language);
  }
}

Locale localeFromTag(String tag) {
  final parts = tag.split('-');
  return Locale.fromSubtags(
    languageCode: parts.first,
    countryCode: parts.length > 1 ? parts[1] : null,
  );
}
