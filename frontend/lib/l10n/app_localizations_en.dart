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
  String get errorUserAlreadyExists =>
      'An account with this email already exists';

  @override
  String get errorMissingCredentials => 'Email and password are required';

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
  String get rejectionInvalidItemName => 'the item name is empty';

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
}
