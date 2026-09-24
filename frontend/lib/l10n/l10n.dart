import 'package:flutter/widgets.dart';

import '../services/api_service.dart';
import '../services/auth_service.dart';
import 'app_localizations.dart';

export 'app_localizations.dart';

extension L10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

Locale resolveSupportedLocale(Locale? locale, Iterable<Locale> supported) =>
    supported.firstWhere(
      (candidate) => candidate.languageCode == locale?.languageCode,
      orElse: () => const Locale('en'),
    );

extension LocalizedErrors on AppLocalizations {
  String authError(AuthError error) => switch (error) {
    AuthError.invalidCredentials => errorInvalidCredentials,
    AuthError.userAlreadyExists => errorUserAlreadyExists,
    AuthError.missingCredentials => errorMissingCredentials,
    AuthError.passwordTooShort => authPasswordTooShort(minPasswordLength),
    AuthError.offline => errorOffline,
    AuthError.invalidLanguage || AuthError.unknown => errorGeneric,
  };

  String sharingError(SharingError error) => switch (error) {
    SharingError.userNotFound => sharingUserNotFound,
    SharingError.notFound => sharingNotFound,
    SharingError.offline => errorOffline,
    SharingError.unknown => errorGeneric,
  };

  /// [code] is a server `rejection_code`.
  String rejectionReason(String code) => switch (code) {
    'version_conflict' => rejectionVersionConflict,
    'basket_not_found' => rejectionBasketNotFound,
    'shop_not_found' => rejectionShopNotFound,
    'basket_item_not_found' => rejectionItemNotFound,
    'item_already_in_basket' => rejectionItemAlreadyInBasket,
    'invalid_item_name' => rejectionInvalidItemName,
    _ => rejectionUnknown,
  };
}

const minPasswordLength = 6;
