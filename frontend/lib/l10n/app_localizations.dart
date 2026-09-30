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
  /// **'the item name is empty or too long'**
  String get rejectionInvalidItemName;

  /// No description provided for @rejectionInvalidName.
  ///
  /// In en, this message translates to:
  /// **'the name is empty or too long'**
  String get rejectionInvalidName;

  /// No description provided for @rejectionIdConflict.
  ///
  /// In en, this message translates to:
  /// **'it clashed with an existing entry'**
  String get rejectionIdConflict;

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

  /// No description provided for @authSignInWith.
  ///
  /// In en, this message translates to:
  /// **'Sign in with {provider}'**
  String authSignInWith(String provider);

  /// No description provided for @authOr.
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get authOr;

  /// No description provided for @authSecondFactorTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirmation code'**
  String get authSecondFactorTitle;

  /// No description provided for @authSecondFactorHint.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code from your authenticator app, or one of your recovery codes.'**
  String get authSecondFactorHint;

  /// No description provided for @authCode.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get authCode;

  /// No description provided for @authConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get authConfirm;

  /// No description provided for @authSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up your authenticator'**
  String get authSetupTitle;

  /// No description provided for @authSetupHint.
  ///
  /// In en, this message translates to:
  /// **'Scan the QR code with an authenticator app, then enter the code it shows.'**
  String get authSetupHint;

  /// No description provided for @authSetupManual.
  ///
  /// In en, this message translates to:
  /// **'Or enter this key manually:'**
  String get authSetupManual;

  /// No description provided for @authRecoveryTitle.
  ///
  /// In en, this message translates to:
  /// **'Your recovery codes'**
  String get authRecoveryTitle;

  /// No description provided for @authRecoveryHint.
  ///
  /// In en, this message translates to:
  /// **'If you lose your authenticator, each of these codes works once instead. Store them somewhere safe, they are not shown again.'**
  String get authRecoveryHint;

  /// No description provided for @authRecoveryCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy codes'**
  String get authRecoveryCopy;

  /// No description provided for @authRecoveryCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get authRecoveryCopied;

  /// No description provided for @authRecoverySaved.
  ///
  /// In en, this message translates to:
  /// **'I\'ve saved them'**
  String get authRecoverySaved;

  /// No description provided for @authVerifyEmailTitle.
  ///
  /// In en, this message translates to:
  /// **'Check your email'**
  String get authVerifyEmailTitle;

  /// No description provided for @authVerifyEmailHint.
  ///
  /// In en, this message translates to:
  /// **'We sent a code to {email}. If you already have an account, that email tells you so instead.'**
  String authVerifyEmailHint(String email);

  /// No description provided for @errorEmailTaken.
  ///
  /// In en, this message translates to:
  /// **'An account with this email already exists'**
  String get errorEmailTaken;

  /// No description provided for @errorPasswordTooLong.
  ///
  /// In en, this message translates to:
  /// **'This password is too long'**
  String get errorPasswordTooLong;

  /// No description provided for @errorInvalidCode.
  ///
  /// In en, this message translates to:
  /// **'Wrong code'**
  String get errorInvalidCode;

  /// No description provided for @errorExpired.
  ///
  /// In en, this message translates to:
  /// **'This took too long, please start again'**
  String get errorExpired;

  /// No description provided for @errorNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'Not possible for this account'**
  String get errorNotAllowed;

  /// No description provided for @errorOidcRejected.
  ///
  /// In en, this message translates to:
  /// **'Sign-in was refused'**
  String get errorOidcRejected;

  /// No description provided for @errorOidcUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The sign-in service is unavailable'**
  String get errorOidcUnavailable;

  /// No description provided for @errorRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts, try again in a minute'**
  String get errorRateLimited;

  /// No description provided for @sharingLoginRequired.
  ///
  /// In en, this message translates to:
  /// **'Create an account to share lists'**
  String get sharingLoginRequired;

  /// No description provided for @account.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get account;

  /// No description provided for @accountGuest.
  ///
  /// In en, this message translates to:
  /// **'Guest on this device'**
  String get accountGuest;

  /// No description provided for @accountCreate.
  ///
  /// In en, this message translates to:
  /// **'Create account or sign in'**
  String get accountCreate;

  /// No description provided for @accountDevices.
  ///
  /// In en, this message translates to:
  /// **'Signed-in devices'**
  String get accountDevices;

  /// No description provided for @accountThisDevice.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get accountThisDevice;

  /// No description provided for @accountLastUsed.
  ///
  /// In en, this message translates to:
  /// **'Last used {date}'**
  String accountLastUsed(String date);

  /// No description provided for @accountSignOutDevice.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get accountSignOutDevice;

  /// No description provided for @accountChangePassword.
  ///
  /// In en, this message translates to:
  /// **'Change password'**
  String get accountChangePassword;

  /// No description provided for @accountCurrentPassword.
  ///
  /// In en, this message translates to:
  /// **'Current password'**
  String get accountCurrentPassword;

  /// No description provided for @accountNewPassword.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get accountNewPassword;

  /// No description provided for @accountReplaceAuthenticator.
  ///
  /// In en, this message translates to:
  /// **'Switch authenticator app'**
  String get accountReplaceAuthenticator;

  /// No description provided for @accountSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get accountSaved;

  /// No description provided for @authSessionEnded.
  ///
  /// In en, this message translates to:
  /// **'You were signed out. Sign in again to sync your latest changes.'**
  String get authSessionEnded;

  /// No description provided for @authDiscardAndContinueAsGuest.
  ///
  /// In en, this message translates to:
  /// **'Discard them and continue as guest'**
  String get authDiscardAndContinueAsGuest;

  /// No description provided for @authForgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Can\'t sign in?'**
  String get authForgotPassword;

  /// No description provided for @authResetTitle.
  ///
  /// In en, this message translates to:
  /// **'Can\'t sign in?'**
  String get authResetTitle;

  /// No description provided for @authResetHint.
  ///
  /// In en, this message translates to:
  /// **'If {email} has an account, we sent a code to it. You also need a code from your authenticator app or one of your recovery codes. Afterwards you can add a new passkey in the settings.'**
  String authResetHint(String email);

  /// No description provided for @authEmailCode.
  ///
  /// In en, this message translates to:
  /// **'Code from the email'**
  String get authEmailCode;

  /// No description provided for @authSecondFactorCode.
  ///
  /// In en, this message translates to:
  /// **'Authenticator or recovery code'**
  String get authSecondFactorCode;

  /// No description provided for @authSignInWithPasskey.
  ///
  /// In en, this message translates to:
  /// **'Sign in with a passkey'**
  String get authSignInWithPasskey;

  /// No description provided for @authUsePasskey.
  ///
  /// In en, this message translates to:
  /// **'Use a passkey or security key'**
  String get authUsePasskey;

  /// No description provided for @accountPasskeys.
  ///
  /// In en, this message translates to:
  /// **'Passkeys and security keys'**
  String get accountPasskeys;

  /// No description provided for @accountAddPasskey.
  ///
  /// In en, this message translates to:
  /// **'Add a passkey or security key'**
  String get accountAddPasskey;

  /// No description provided for @accountPasskeyNeverUsed.
  ///
  /// In en, this message translates to:
  /// **'Not used yet'**
  String get accountPasskeyNeverUsed;

  /// No description provided for @errorPasskeyRejected.
  ///
  /// In en, this message translates to:
  /// **'The passkey wasn\'t accepted'**
  String get errorPasskeyRejected;

  /// No description provided for @errorPasskeyUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Passkeys aren\'t available on this device'**
  String get errorPasskeyUnsupported;

  /// No description provided for @authPasswordOptional.
  ///
  /// In en, this message translates to:
  /// **'Password (optional)'**
  String get authPasswordOptional;

  /// No description provided for @authChooseMethodTitle.
  ///
  /// In en, this message translates to:
  /// **'How do you want to sign in?'**
  String get authChooseMethodTitle;

  /// No description provided for @authChooseMethodHint.
  ///
  /// In en, this message translates to:
  /// **'With a passkey, your phone or security key confirms it\'s you, no password needed. With a password, an authenticator app adds the second step.'**
  String get authChooseMethodHint;

  /// No description provided for @authCreatePasskey.
  ///
  /// In en, this message translates to:
  /// **'Create a passkey'**
  String get authCreatePasskey;

  /// No description provided for @authUseAuthenticatorApp.
  ///
  /// In en, this message translates to:
  /// **'Use an authenticator app'**
  String get authUseAuthenticatorApp;

  /// No description provided for @accountNewPasswordOptional.
  ///
  /// In en, this message translates to:
  /// **'New password (optional)'**
  String get accountNewPasswordOptional;

  /// No description provided for @accountSetPassword.
  ///
  /// In en, this message translates to:
  /// **'Set a password'**
  String get accountSetPassword;

  /// No description provided for @accountRemovePassword.
  ///
  /// In en, this message translates to:
  /// **'Remove password'**
  String get accountRemovePassword;

  /// No description provided for @accountSetUpAuthenticator.
  ///
  /// In en, this message translates to:
  /// **'Set up an authenticator app'**
  String get accountSetUpAuthenticator;

  /// No description provided for @accountRemoveAuthenticator.
  ///
  /// In en, this message translates to:
  /// **'Remove authenticator app'**
  String get accountRemoveAuthenticator;

  /// No description provided for @errorLastWayIn.
  ///
  /// In en, this message translates to:
  /// **'That would leave no way to sign in'**
  String get errorLastWayIn;

  /// No description provided for @authUseRecoveryCode.
  ///
  /// In en, this message translates to:
  /// **'Use a recovery code instead'**
  String get authUseRecoveryCode;

  /// No description provided for @authUseAuthenticatorCode.
  ///
  /// In en, this message translates to:
  /// **'Use an authenticator code'**
  String get authUseAuthenticatorCode;

  /// No description provided for @legalImprint.
  ///
  /// In en, this message translates to:
  /// **'Legal notice'**
  String get legalImprint;

  /// No description provided for @legalPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get legalPrivacy;

  /// No description provided for @legalUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Not available offline yet. Open it once while connected, then it\'s saved on this device.'**
  String get legalUnavailable;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @privacyNotice.
  ///
  /// In en, this message translates to:
  /// **'Your lists are stored on our server, so they sync between your devices. Learn more in the privacy policy.'**
  String get privacyNotice;

  /// No description provided for @accountChangeEmail.
  ///
  /// In en, this message translates to:
  /// **'Change email'**
  String get accountChangeEmail;

  /// No description provided for @accountNewEmail.
  ///
  /// In en, this message translates to:
  /// **'New email'**
  String get accountNewEmail;

  /// No description provided for @accountEmailCodeSent.
  ///
  /// In en, this message translates to:
  /// **'We sent a code to {email}.'**
  String accountEmailCodeSent(String email);

  /// No description provided for @server.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get server;

  /// No description provided for @serverHint.
  ///
  /// In en, this message translates to:
  /// **'The address of the server that stores your lists. Only change it if you run your own.'**
  String get serverHint;

  /// No description provided for @serverUseDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get serverUseDefault;

  /// No description provided for @serverInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter an address starting with https://'**
  String get serverInvalid;

  /// No description provided for @serverUnreachable.
  ///
  /// In en, this message translates to:
  /// **'No server of this app answers at this address'**
  String get serverUnreachable;

  /// No description provided for @serverSwitch.
  ///
  /// In en, this message translates to:
  /// **'Switch'**
  String get serverSwitch;

  /// No description provided for @serverSwitchWarning.
  ///
  /// In en, this message translates to:
  /// **'Switching servers signs you out and removes the lists from this device. Lists of an account stay on the old server; a guest\'s lists are lost.'**
  String get serverSwitchWarning;

  /// No description provided for @accountDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete account'**
  String get accountDelete;

  /// No description provided for @accountDeleteWarning.
  ///
  /// In en, this message translates to:
  /// **'This deletes your account, your purchase history and every basket and shop that only you use. Shared baskets and shops stay with their other members. This can\'t be undone.'**
  String get accountDeleteWarning;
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
