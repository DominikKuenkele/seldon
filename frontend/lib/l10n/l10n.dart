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
    AuthError.invalidEmail => authInvalidEmail,
    AuthError.emailTaken => errorEmailTaken,
    AuthError.passwordTooShort => authPasswordTooShort(minPasswordLength),
    AuthError.passwordTooLong => errorPasswordTooLong,
    AuthError.expired => errorExpired,
    AuthError.invalidCode => errorInvalidCode,
    AuthError.notAllowed => errorNotAllowed,
    AuthError.oidcRejected => errorOidcRejected,
    AuthError.oidcUnavailable => errorOidcUnavailable,
    AuthError.passkeyRejected => errorPasskeyRejected,
    AuthError.passkeyUnsupported => errorPasskeyUnsupported,
    AuthError.lastWayIn => errorLastWayIn,
    AuthError.rateLimited => errorRateLimited,
    AuthError.offline => errorOffline,
    AuthError.cancelled ||
    AuthError.invalidLanguage ||
    AuthError.unknown => errorGeneric,
  };

  String sharingError(SharingError error) => switch (error) {
    SharingError.userNotFound => sharingUserNotFound,
    SharingError.ownEmail => sharingOwnEmail,
    SharingError.notFound => sharingNotFound,
    SharingError.loginRequired => sharingLoginRequired,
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
    'invalid_amount' => rejectionInvalidAmount,
    'invalid_item_name' => rejectionInvalidItemName,
    'invalid_name' => rejectionInvalidName,
    'id_conflict' => rejectionIdConflict,
    _ => rejectionUnknown,
  };
}

const minPasswordLength = 10;
