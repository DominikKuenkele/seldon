// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get languageName => 'English';

  @override
  String get appTitle => 'Shopping List';

  @override
  String get appHeader => 'Shopping';

  @override
  String get authWelcomeBack => 'Welcome back';

  @override
  String get authCreateAccount => 'Create account';

  @override
  String get authEmail => 'Email';

  @override
  String get authPassword => 'Password';

  @override
  String get authEnterEmail => 'Please enter your email';

  @override
  String get authInvalidEmail => 'Please enter a valid email';

  @override
  String get authEnterPassword => 'Please enter your password';

  @override
  String authPasswordTooShort(int minLength) {
    return 'Password must be at least $minLength characters';
  }

  @override
  String get authLogin => 'Login';

  @override
  String get authRegister => 'Register';

  @override
  String get authSwitchToRegister => 'Don\'t have an account? Register';

  @override
  String get authSwitchToLogin => 'Already have an account? Login';

  @override
  String get errorInvalidCredentials => 'Invalid email or password';

  @override
  String get errorOffline => 'No connection to the server';

  @override
  String get errorGeneric => 'Something went wrong';

  @override
  String get errorLoadFailed => 'Could not load data';

  @override
  String changeNotSaved(String reason) {
    return 'Change could not be saved: $reason';
  }

  @override
  String get rejectionVersionConflict => 'it was changed on another device';

  @override
  String get rejectionBasketNotFound => 'the basket no longer exists';

  @override
  String get rejectionShopNotFound => 'the shop no longer exists';

  @override
  String get rejectionItemNotFound => 'the item is no longer in the basket';

  @override
  String get rejectionItemAlreadyInBasket =>
      'the item is already in the basket';

  @override
  String get rejectionInvalidItemName => 'the item name is empty or too long';

  @override
  String get rejectionInvalidName => 'the name is empty or too long';

  @override
  String get rejectionIdConflict => 'it clashed with an existing entry';

  @override
  String get rejectionUnknown => 'unknown reason';

  @override
  String get loading => 'Loading...';

  @override
  String get noBasket => 'No Basket';

  @override
  String get noShop => 'No Shop';

  @override
  String get selectBasket => 'Select Basket';

  @override
  String get selectShop => 'Select Shop';

  @override
  String get createBasket => 'Create Basket';

  @override
  String get createShop => 'Create Shop';

  @override
  String get basketNameHint => 'Enter basket name';

  @override
  String get shopNameHint => 'Enter shop name';

  @override
  String get deleteBasket => 'Delete Basket';

  @override
  String get deleteShop => 'Delete Shop';

  @override
  String deleteConfirmation(String name) {
    return 'Are you sure you want to delete \"$name\"?';
  }

  @override
  String get cancel => 'Cancel';

  @override
  String get delete => 'Delete';

  @override
  String get create => 'Create';

  @override
  String get add => 'Add';

  @override
  String get remove => 'Remove';

  @override
  String get leave => 'Leave';

  @override
  String get share => 'Share';

  @override
  String get shared => 'Shared';

  @override
  String get offlineShowingLastSynced =>
      'Offline — showing the last synced data';

  @override
  String get selectShopBeforeConsuming =>
      'Create or select a shop before marking items as bought';

  @override
  String get addItemHint => 'Add item...';

  @override
  String get emptyNoBasket => 'No basket yet';

  @override
  String get emptyNothingToBuy => 'Nothing to buy';

  @override
  String get emptyNoBaskets => 'No baskets yet';

  @override
  String get emptyNoShops => 'No shops yet';

  @override
  String get settings => 'Settings';

  @override
  String get refresh => 'Refresh';

  @override
  String get about => 'About';

  @override
  String get logout => 'Logout';

  @override
  String get language => 'Language';

  @override
  String get languageSystemDefault => 'System default';

  @override
  String languageNotSaved(String reason) {
    return 'Language could not be saved: $reason';
  }

  @override
  String shareTitle(String name) {
    return 'Share \"$name\"';
  }

  @override
  String get shareExplanation =>
      'Everyone here can edit, share, remove members and delete it.';

  @override
  String memberYou(String email) {
    return '$email (you)';
  }

  @override
  String get addByEmailHint => 'Add by email';

  @override
  String get leaveBasketTitle => 'Leave basket?';

  @override
  String get leaveShopTitle => 'Leave shop?';

  @override
  String leaveMessage(String name) {
    return '\"$name\" will disappear from your devices. If you are the last member, it is deleted.';
  }

  @override
  String get removeMemberTitle => 'Remove member?';

  @override
  String removeMemberMessage(String email, String name) {
    return '$email will lose access to \"$name\".';
  }

  @override
  String get sharingUserNotFound => 'No account with that email';

  @override
  String get sharingNotFound => 'Not found, or no longer shared with you';

  @override
  String authSignInWith(String provider) {
    return 'Sign in with $provider';
  }

  @override
  String get authOr => 'or';

  @override
  String get authSecondFactorTitle => 'Confirmation code';

  @override
  String get authSecondFactorHint =>
      'Enter the 6-digit code from your authenticator app, or one of your recovery codes.';

  @override
  String get authCode => 'Code';

  @override
  String get authConfirm => 'Confirm';

  @override
  String get authSetupTitle => 'Set up your authenticator';

  @override
  String get authSetupHint =>
      'Scan the QR code with an authenticator app, then enter the code it shows.';

  @override
  String get authSetupManual => 'Or enter this key manually:';

  @override
  String get authRecoveryTitle => 'Your recovery codes';

  @override
  String get authRecoveryHint =>
      'If you lose your authenticator, each of these codes works once instead. Store them somewhere safe, they are not shown again.';

  @override
  String get authRecoveryCopy => 'Copy codes';

  @override
  String get authRecoveryCopied => 'Copied';

  @override
  String get authRecoverySaved => 'I\'ve saved them';

  @override
  String get authVerifyEmailTitle => 'Check your email';

  @override
  String authVerifyEmailHint(String email) {
    return 'We sent a code to $email. If you already have an account, that email tells you so instead.';
  }

  @override
  String get errorEmailTaken => 'An account with this email already exists';

  @override
  String get errorPasswordTooLong => 'This password is too long';

  @override
  String get errorInvalidCode => 'Wrong code';

  @override
  String get errorExpired => 'This took too long, please start again';

  @override
  String get errorNotAllowed => 'Not possible for this account';

  @override
  String get errorOidcRejected => 'Sign-in was refused';

  @override
  String get errorOidcUnavailable => 'The sign-in service is unavailable';

  @override
  String get errorRateLimited => 'Too many attempts, try again in a minute';

  @override
  String get sharingLoginRequired => 'Create an account to share lists';

  @override
  String get account => 'Account';

  @override
  String get accountGuest => 'Guest on this device';

  @override
  String get accountCreate => 'Create account or sign in';

  @override
  String get accountDevices => 'Signed-in devices';

  @override
  String get accountThisDevice => 'This device';

  @override
  String accountLastUsed(String date) {
    return 'Last used $date';
  }

  @override
  String get accountSignOutDevice => 'Sign out';

  @override
  String get accountChangePassword => 'Change password';

  @override
  String get accountCurrentPassword => 'Current password';

  @override
  String get accountNewPassword => 'New password';

  @override
  String get accountReplaceAuthenticator => 'Switch authenticator app';

  @override
  String get accountSaved => 'Saved';

  @override
  String get authSessionEnded =>
      'You were signed out. Sign in again to sync your latest changes.';

  @override
  String get authDiscardAndContinueAsGuest =>
      'Discard them and continue as guest';

  @override
  String get authForgotPassword => 'Can\'t sign in?';

  @override
  String get authResetTitle => 'Can\'t sign in?';

  @override
  String authResetHint(String email) {
    return 'If $email has an account, we sent a code to it. You also need a code from your authenticator app or one of your recovery codes. Afterwards you can add a new passkey in the settings.';
  }

  @override
  String get authEmailCode => 'Code from the email';

  @override
  String get authSecondFactorCode => 'Authenticator or recovery code';

  @override
  String get authSignInWithPasskey => 'Sign in with a passkey';

  @override
  String get authUsePasskey => 'Use a passkey or security key';

  @override
  String get accountPasskeys => 'Passkeys and security keys';

  @override
  String get accountAddPasskey => 'Add a passkey or security key';

  @override
  String get accountPasskeyNeverUsed => 'Not used yet';

  @override
  String get errorPasskeyRejected => 'The passkey wasn\'t accepted';

  @override
  String get errorPasskeyUnsupported =>
      'Passkeys aren\'t available on this device';

  @override
  String get authPasswordOptional => 'Password (optional)';

  @override
  String get authChooseMethodTitle => 'How do you want to sign in?';

  @override
  String get authChooseMethodHint =>
      'With a passkey, your phone or security key confirms it\'s you, no password needed. With a password, an authenticator app adds the second step.';

  @override
  String get authCreatePasskey => 'Create a passkey';

  @override
  String get authUseAuthenticatorApp => 'Use an authenticator app';

  @override
  String get accountNewPasswordOptional => 'New password (optional)';

  @override
  String get accountSetPassword => 'Set a password';

  @override
  String get accountRemovePassword => 'Remove password';

  @override
  String get accountSetUpAuthenticator => 'Set up an authenticator app';

  @override
  String get accountRemoveAuthenticator => 'Remove authenticator app';

  @override
  String get errorLastWayIn => 'That would leave no way to sign in';

  @override
  String get authUseRecoveryCode => 'Use a recovery code instead';

  @override
  String get authUseAuthenticatorCode => 'Use an authenticator code';

  @override
  String get legalImprint => 'Legal notice';

  @override
  String get legalPrivacy => 'Privacy policy';

  @override
  String get legalUnavailable =>
      'Not available offline yet. Open it once while connected, then it\'s saved on this device.';

  @override
  String get ok => 'OK';

  @override
  String get privacyNotice =>
      'Your lists are stored on our server, so they sync between your devices. Learn more in the privacy policy.';

  @override
  String get accountChangeEmail => 'Change email';

  @override
  String get accountNewEmail => 'New email';

  @override
  String accountEmailCodeSent(String email) {
    return 'We sent a code to $email.';
  }

  @override
  String get server => 'Server';

  @override
  String get serverHint =>
      'The address of the server that stores your lists. Only change it if you run your own.';

  @override
  String get serverUseDefault => 'Default';

  @override
  String get serverInvalid => 'Enter an address starting with https://';

  @override
  String get serverUnreachable =>
      'No server of this app answers at this address';

  @override
  String get serverSwitch => 'Switch';

  @override
  String get serverSwitchWarning =>
      'Switching servers signs you out and removes the lists from this device. Lists of an account stay on the old server; a guest\'s lists are lost.';

  @override
  String get accountDelete => 'Delete account';

  @override
  String get accountDeleteWarning =>
      'This deletes your account, your purchase history and every basket and shop that only you use. Shared baskets and shops stay with their other members. This can\'t be undone.';
}
