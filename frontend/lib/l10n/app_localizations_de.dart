// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get languageName => 'Deutsch';

  @override
  String get appTitle => 'Einkaufsliste';

  @override
  String get appHeader => 'Einkaufen';

  @override
  String get authWelcomeBack => 'Willkommen zurück';

  @override
  String get authCreateAccount => 'Konto erstellen';

  @override
  String get authEmail => 'E-Mail';

  @override
  String get authPassword => 'Passwort';

  @override
  String get authEnterEmail => 'Bitte gib deine E-Mail-Adresse ein';

  @override
  String get authInvalidEmail => 'Bitte gib eine gültige E-Mail-Adresse ein';

  @override
  String get authEnterPassword => 'Bitte gib dein Passwort ein';

  @override
  String authPasswordTooShort(int minLength) {
    return 'Das Passwort muss mindestens $minLength Zeichen lang sein';
  }

  @override
  String get authLogin => 'Anmelden';

  @override
  String get authRegister => 'Registrieren';

  @override
  String get authSwitchToRegister => 'Noch kein Konto? Registrieren';

  @override
  String get authSwitchToLogin => 'Schon ein Konto? Anmelden';

  @override
  String get errorInvalidCredentials => 'E-Mail oder Passwort ist falsch';

  @override
  String get errorUserAlreadyExists =>
      'Es gibt bereits ein Konto mit dieser E-Mail-Adresse';

  @override
  String get errorMissingCredentials => 'E-Mail und Passwort sind erforderlich';

  @override
  String get errorOffline => 'Keine Verbindung zum Server';

  @override
  String get errorGeneric => 'Etwas ist schiefgelaufen';

  @override
  String get errorLoadFailed => 'Daten konnten nicht geladen werden';

  @override
  String changeNotSaved(String reason) {
    return 'Änderung konnte nicht gespeichert werden: $reason';
  }

  @override
  String get rejectionVersionConflict =>
      'sie wurde auf einem anderen Gerät geändert';

  @override
  String get rejectionBasketNotFound => 'der Korb existiert nicht mehr';

  @override
  String get rejectionShopNotFound => 'der Laden existiert nicht mehr';

  @override
  String get rejectionItemNotFound => 'der Artikel ist nicht mehr im Korb';

  @override
  String get rejectionItemAlreadyInBasket => 'der Artikel ist bereits im Korb';

  @override
  String get rejectionInvalidItemName => 'der Artikelname ist leer';

  @override
  String get rejectionUnknown => 'unbekannter Grund';

  @override
  String get loading => 'Lädt...';

  @override
  String get noBasket => 'Kein Korb';

  @override
  String get noShop => 'Kein Laden';

  @override
  String get selectBasket => 'Korb wählen';

  @override
  String get selectShop => 'Laden wählen';

  @override
  String get createBasket => 'Korb erstellen';

  @override
  String get createShop => 'Laden erstellen';

  @override
  String get basketNameHint => 'Name des Korbs';

  @override
  String get shopNameHint => 'Name des Ladens';

  @override
  String get deleteBasket => 'Korb löschen';

  @override
  String get deleteShop => 'Laden löschen';

  @override
  String deleteConfirmation(String name) {
    return 'Möchtest du „$name“ wirklich löschen?';
  }

  @override
  String get cancel => 'Abbrechen';

  @override
  String get delete => 'Löschen';

  @override
  String get create => 'Erstellen';

  @override
  String get add => 'Hinzufügen';

  @override
  String get remove => 'Entfernen';

  @override
  String get leave => 'Verlassen';

  @override
  String get share => 'Teilen';

  @override
  String get shared => 'Geteilt';

  @override
  String get offlineShowingLastSynced =>
      'Offline – zeige den zuletzt synchronisierten Stand';

  @override
  String get selectShopBeforeConsuming =>
      'Erstelle oder wähle einen Laden, bevor du Artikel abhakst';

  @override
  String get addItemHint => 'Artikel hinzufügen...';

  @override
  String get emptyNoBasket => 'Noch kein Korb';

  @override
  String get emptyNothingToBuy => 'Nichts zu kaufen';

  @override
  String get emptyNoBaskets => 'Noch keine Körbe';

  @override
  String get emptyNoShops => 'Noch keine Läden';

  @override
  String get settings => 'Einstellungen';

  @override
  String get refresh => 'Aktualisieren';

  @override
  String get about => 'Über';

  @override
  String get logout => 'Abmelden';

  @override
  String get language => 'Sprache';

  @override
  String get languageSystemDefault => 'Systemsprache';

  @override
  String languageNotSaved(String reason) {
    return 'Sprache konnte nicht gespeichert werden: $reason';
  }

  @override
  String shareTitle(String name) {
    return '„$name“ teilen';
  }

  @override
  String get shareExplanation =>
      'Alle hier können bearbeiten, teilen, Mitglieder entfernen und löschen.';

  @override
  String memberYou(String email) {
    return '$email (du)';
  }

  @override
  String get addByEmailHint => 'Per E-Mail hinzufügen';

  @override
  String get leaveBasketTitle => 'Korb verlassen?';

  @override
  String get leaveShopTitle => 'Laden verlassen?';

  @override
  String leaveMessage(String name) {
    return '„$name“ verschwindet von deinen Geräten. Bist du das letzte Mitglied, wird es gelöscht.';
  }

  @override
  String get removeMemberTitle => 'Mitglied entfernen?';

  @override
  String removeMemberMessage(String email, String name) {
    return '$email verliert den Zugriff auf „$name“.';
  }

  @override
  String get sharingUserNotFound => 'Kein Konto mit dieser E-Mail-Adresse';

  @override
  String get sharingNotFound =>
      'Nicht gefunden oder nicht mehr mit dir geteilt';
}
