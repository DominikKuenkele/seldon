import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
  ];

  /// No description provided for @languageName.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageName;

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Shopping List'**
  String get appTitle;

  /// No description provided for @appHeader.
  ///
  /// In en, this message translates to:
  /// **'Shopping'**
  String get appHeader;

  /// No description provided for @authWelcomeBack.
  ///
  /// In en, this message translates to:
  /// **'Welcome back'**
  String get authWelcomeBack;

  /// No description provided for @authCreateAccount.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get authCreateAccount;

  /// No description provided for @authEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get authEmail;

  /// No description provided for @authPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get authPassword;

  /// No description provided for @authEnterEmail.
  ///
  /// In en, this message translates to:
  /// **'Please enter your email'**
  String get authEnterEmail;

  /// No description provided for @authInvalidEmail.
  ///
  /// In en, this message translates to:
  /// **'Please enter a valid email'**
  String get authInvalidEmail;

  /// No description provided for @authEnterPassword.
  ///
  /// In en, this message translates to:
  /// **'Please enter your password'**
  String get authEnterPassword;

  /// No description provided for @authPasswordTooShort.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least {minLength} characters'**
  String authPasswordTooShort(int minLength);

  /// No description provided for @authLogin.
  ///
  /// In en, this message translates to:
  /// **'Login'**
  String get authLogin;

  /// No description provided for @authRegister.
  ///
  /// In en, this message translates to:
  /// **'Register'**
  String get authRegister;

  /// No description provided for @authSwitchToRegister.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account? Register'**
  String get authSwitchToRegister;

  /// No description provided for @authSwitchToLogin.
  ///
  /// In en, this message translates to:
  /// **'Already have an account? Login'**
  String get authSwitchToLogin;

  /// No description provided for @errorInvalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'Invalid email or password'**
  String get errorInvalidCredentials;

  /// No description provided for @errorUserAlreadyExists.
  ///
  /// In en, this message translates to:
  /// **'An account with this email already exists'**
  String get errorUserAlreadyExists;

  /// No description provided for @errorMissingCredentials.
  ///
  /// In en, this message translates to:
  /// **'Email and password are required'**
  String get errorMissingCredentials;

  /// No description provided for @errorOffline.
  ///
  /// In en, this message translates to:
  /// **'No connection to the server'**
  String get errorOffline;

  /// No description provided for @errorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get errorGeneric;

  /// No description provided for @errorLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load data'**
  String get errorLoadFailed;

  /// No description provided for @changeNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Change could not be saved: {reason}'**
  String changeNotSaved(String reason);

  /// No description provided for @rejectionVersionConflict.
  ///
  /// In en, this message translates to:
  /// **'it was changed on another device'**
  String get rejectionVersionConflict;

  /// No description provided for @rejectionBasketNotFound.
  ///
  /// In en, this message translates to:
  /// **'the basket no longer exists'**
  String get rejectionBasketNotFound;

  /// No description provided for @rejectionShopNotFound.
  ///
  /// In en, this message translates to:
  /// **'the shop no longer exists'**
  String get rejectionShopNotFound;

  /// No description provided for @rejectionItemNotFound.
  ///
  /// In en, this message translates to:
  /// **'the item is no longer in the basket'**
  String get rejectionItemNotFound;

  /// No description provided for @rejectionItemAlreadyInBasket.
  ///
  /// In en, this message translates to:
  /// **'the item is already in the basket'**
  String get rejectionItemAlreadyInBasket;

  /// No description provided for @rejectionInvalidItemName.
  ///
  /// In en, this message translates to:
  /// **'the item name is empty'**
  String get rejectionInvalidItemName;

  /// No description provided for @rejectionUnknown.
  ///
  /// In en, this message translates to:
  /// **'unknown reason'**
  String get rejectionUnknown;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading...'**
  String get loading;

  /// No description provided for @noBasket.
  ///
  /// In en, this message translates to:
  /// **'No Basket'**
  String get noBasket;

  /// No description provided for @noShop.
  ///
  /// In en, this message translates to:
  /// **'No Shop'**
  String get noShop;

  /// No description provided for @selectBasket.
  ///
  /// In en, this message translates to:
  /// **'Select Basket'**
  String get selectBasket;

  /// No description provided for @selectShop.
  ///
  /// In en, this message translates to:
  /// **'Select Shop'**
  String get selectShop;

  /// No description provided for @createBasket.
  ///
  /// In en, this message translates to:
  /// **'Create Basket'**
  String get createBasket;

  /// No description provided for @createShop.
  ///
  /// In en, this message translates to:
  /// **'Create Shop'**
  String get createShop;

  /// No description provided for @basketNameHint.
  ///
  /// In en, this message translates to:
  /// **'Enter basket name'**
  String get basketNameHint;

  /// No description provided for @shopNameHint.
  ///
  /// In en, this message translates to:
  /// **'Enter shop name'**
  String get shopNameHint;

  /// No description provided for @deleteBasket.
  ///
  /// In en, this message translates to:
  /// **'Delete Basket'**
  String get deleteBasket;

  /// No description provided for @deleteShop.
  ///
  /// In en, this message translates to:
  /// **'Delete Shop'**
  String get deleteShop;

  /// No description provided for @deleteConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete \"{name}\"?'**
  String deleteConfirmation(String name);

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// No description provided for @leave.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get leave;

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// No description provided for @shared.
  ///
  /// In en, this message translates to:
  /// **'Shared'**
  String get shared;

  /// No description provided for @offlineShowingLastSynced.
  ///
  /// In en, this message translates to:
  /// **'Offline — showing the last synced data'**
  String get offlineShowingLastSynced;

  /// No description provided for @selectShopBeforeConsuming.
  ///
  /// In en, this message translates to:
  /// **'Create or select a shop before marking items as bought'**
  String get selectShopBeforeConsuming;

  /// No description provided for @addItemHint.
  ///
  /// In en, this message translates to:
  /// **'Add item...'**
  String get addItemHint;

  /// No description provided for @emptyNoBasket.
  ///
  /// In en, this message translates to:
  /// **'No basket yet'**
  String get emptyNoBasket;

  /// No description provided for @emptyNothingToBuy.
  ///
  /// In en, this message translates to:
  /// **'Nothing to buy'**
  String get emptyNothingToBuy;

  /// No description provided for @emptyNoBaskets.
  ///
  /// In en, this message translates to:
  /// **'No baskets yet'**
  String get emptyNoBaskets;

  /// No description provided for @emptyNoShops.
  ///
  /// In en, this message translates to:
  /// **'No shops yet'**
  String get emptyNoShops;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get logout;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageSystemDefault.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get languageSystemDefault;

  /// No description provided for @languageNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Language could not be saved: {reason}'**
  String languageNotSaved(String reason);

  /// No description provided for @shareTitle.
  ///
  /// In en, this message translates to:
  /// **'Share \"{name}\"'**
  String shareTitle(String name);

  /// No description provided for @shareExplanation.
  ///
  /// In en, this message translates to:
  /// **'Everyone here can edit, share, remove members and delete it.'**
  String get shareExplanation;

  /// No description provided for @memberYou.
  ///
  /// In en, this message translates to:
  /// **'{email} (you)'**
  String memberYou(String email);

  /// No description provided for @addByEmailHint.
  ///
  /// In en, this message translates to:
  /// **'Add by email'**
  String get addByEmailHint;

  /// No description provided for @leaveBasketTitle.
  ///
  /// In en, this message translates to:
  /// **'Leave basket?'**
  String get leaveBasketTitle;

  /// No description provided for @leaveShopTitle.
  ///
  /// In en, this message translates to:
  /// **'Leave shop?'**
  String get leaveShopTitle;

  /// No description provided for @leaveMessage.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" will disappear from your devices. If you are the last member, it is deleted.'**
  String leaveMessage(String name);

  /// No description provided for @removeMemberTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove member?'**
  String get removeMemberTitle;

  /// No description provided for @removeMemberMessage.
  ///
  /// In en, this message translates to:
  /// **'{email} will lose access to \"{name}\".'**
  String removeMemberMessage(String email, String name);

  /// No description provided for @sharingUserNotFound.
  ///
  /// In en, this message translates to:
  /// **'No account with that email'**
  String get sharingUserNotFound;

  /// No description provided for @sharingNotFound.
  ///
  /// In en, this message translates to:
  /// **'Not found, or no longer shared with you'**
  String get sharingNotFound;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['de', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
