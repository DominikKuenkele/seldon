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
  String get rejectionInvalidItemName =>
      'der Artikelname ist leer oder zu lang';

  @override
  String get rejectionInvalidName => 'der Name ist leer oder zu lang';

  @override
  String get rejectionIdConflict =>
      'es gab einen Konflikt mit einem vorhandenen Eintrag';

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

  @override
  String authSignInWith(String provider) {
    return 'Mit $provider anmelden';
  }

  @override
  String get authOr => 'oder';

  @override
  String get authSecondFactorTitle => 'Bestätigungscode';

  @override
  String get authSecondFactorHint =>
      'Gib den 6-stelligen Code aus deiner Authenticator-App oder einen deiner Wiederherstellungscodes ein.';

  @override
  String get authCode => 'Code';

  @override
  String get authConfirm => 'Bestätigen';

  @override
  String get authSetupTitle => 'Authenticator einrichten';

  @override
  String get authSetupHint =>
      'Scanne den QR-Code mit einer Authenticator-App und gib den angezeigten Code ein.';

  @override
  String get authSetupManual => 'Oder gib diesen Schlüssel manuell ein:';

  @override
  String get authRecoveryTitle => 'Deine Wiederherstellungscodes';

  @override
  String get authRecoveryHint =>
      'Falls du deinen Authenticator verlierst, funktioniert jeder dieser Codes einmal stattdessen. Bewahre sie sicher auf, sie werden nicht noch einmal angezeigt.';

  @override
  String get authRecoveryCopy => 'Codes kopieren';

  @override
  String get authRecoveryCopied => 'Kopiert';

  @override
  String get authRecoverySaved => 'Gespeichert';

  @override
  String get authVerifyEmailTitle => 'Prüfe dein Postfach';

  @override
  String authVerifyEmailHint(String email) {
    return 'Wir haben einen Code an $email geschickt. Hast du schon ein Konto, steht das stattdessen in der E-Mail.';
  }

  @override
  String get errorEmailTaken =>
      'Es gibt bereits ein Konto mit dieser E-Mail-Adresse';

  @override
  String get errorPasswordTooLong => 'Dieses Passwort ist zu lang';

  @override
  String get errorInvalidCode => 'Falscher Code';

  @override
  String get errorExpired => 'Das hat zu lange gedauert, bitte beginne neu';

  @override
  String get errorNotAllowed => 'Für dieses Konto nicht möglich';

  @override
  String get errorOidcRejected => 'Die Anmeldung wurde abgelehnt';

  @override
  String get errorOidcUnavailable => 'Der Anmeldedienst ist nicht erreichbar';

  @override
  String get errorRateLimited =>
      'Zu viele Versuche, bitte in einer Minute erneut';

  @override
  String get sharingLoginRequired => 'Zum Teilen brauchst du ein Konto';

  @override
  String get account => 'Konto';

  @override
  String get accountGuest => 'Gast auf diesem Gerät';

  @override
  String get accountCreate => 'Konto erstellen oder anmelden';

  @override
  String get accountDevices => 'Angemeldete Geräte';

  @override
  String get accountThisDevice => 'Dieses Gerät';

  @override
  String accountLastUsed(String date) {
    return 'Zuletzt genutzt $date';
  }

  @override
  String get accountSignOutDevice => 'Abmelden';

  @override
  String get accountChangePassword => 'Passwort ändern';

  @override
  String get accountCurrentPassword => 'Aktuelles Passwort';

  @override
  String get accountNewPassword => 'Neues Passwort';

  @override
  String get accountReplaceAuthenticator => 'Authenticator-App wechseln';

  @override
  String get accountSaved => 'Gespeichert';

  @override
  String get authSessionEnded =>
      'Du wurdest abgemeldet. Melde dich erneut an, um deine letzten Änderungen zu synchronisieren.';

  @override
  String get authDiscardAndContinueAsGuest =>
      'Verwerfen und als Gast fortfahren';

  @override
  String get authForgotPassword => 'Kein Zugang mehr?';

  @override
  String get authResetTitle => 'Kein Zugang mehr?';

  @override
  String authResetHint(String email) {
    return 'Hat $email ein Konto, haben wir einen Code dorthin geschickt. Außerdem brauchst du einen Code aus deiner Authenticator-App oder einen deiner Wiederherstellungscodes. Danach kannst du in den Einstellungen einen neuen Passkey anlegen.';
  }

  @override
  String get authEmailCode => 'Code aus der E-Mail';

  @override
  String get authSecondFactorCode =>
      'Authenticator- oder Wiederherstellungscode';

  @override
  String get authSignInWithPasskey => 'Mit Passkey anmelden';

  @override
  String get authUsePasskey => 'Passkey oder Sicherheitsschlüssel verwenden';

  @override
  String get accountPasskeys => 'Passkeys und Sicherheitsschlüssel';

  @override
  String get accountAddPasskey =>
      'Passkey oder Sicherheitsschlüssel hinzufügen';

  @override
  String get accountPasskeyNeverUsed => 'Noch nicht verwendet';

  @override
  String get errorPasskeyRejected => 'Der Passkey wurde nicht akzeptiert';

  @override
  String get errorPasskeyUnsupported =>
      'Passkeys sind auf diesem Gerät nicht verfügbar';

  @override
  String get authPasswordOptional => 'Passwort (optional)';

  @override
  String get authChooseMethodTitle => 'Wie möchtest du dich anmelden?';

  @override
  String get authChooseMethodHint =>
      'Mit einem Passkey bestätigt dein Handy oder Sicherheitsschlüssel, dass du es bist, ganz ohne Passwort. Mit Passwort kommt eine Authenticator-App als zweiter Schritt dazu.';

  @override
  String get authCreatePasskey => 'Passkey erstellen';

  @override
  String get authUseAuthenticatorApp => 'Authenticator-App verwenden';

  @override
  String get accountNewPasswordOptional => 'Neues Passwort (optional)';

  @override
  String get accountSetPassword => 'Passwort festlegen';

  @override
  String get accountRemovePassword => 'Passwort entfernen';

  @override
  String get accountSetUpAuthenticator => 'Authenticator-App einrichten';

  @override
  String get accountRemoveAuthenticator => 'Authenticator-App entfernen';

  @override
  String get errorLastWayIn =>
      'Dann gäbe es keine Möglichkeit mehr, dich anzumelden';

  @override
  String get authUseRecoveryCode =>
      'Stattdessen Wiederherstellungscode verwenden';

  @override
  String get authUseAuthenticatorCode => 'Authenticator-Code verwenden';

  @override
  String get legalImprint => 'Impressum';

  @override
  String get legalPrivacy => 'Datenschutzerklärung';

  @override
  String get legalUnavailable =>
      'Noch nicht offline verfügbar. Öffne es einmal mit Verbindung, dann ist es auf diesem Gerät gespeichert.';

  @override
  String get ok => 'OK';

  @override
  String get privacyNotice =>
      'Deine Listen werden auf unserem Server gespeichert, damit sie zwischen deinen Geräten synchronisiert werden. Mehr dazu in der Datenschutzerklärung.';

  @override
  String get accountChangeEmail => 'E-Mail-Adresse ändern';

  @override
  String get accountNewEmail => 'Neue E-Mail-Adresse';

  @override
  String accountEmailCodeSent(String email) {
    return 'Wir haben einen Code an $email gesendet.';
  }

  @override
  String get server => 'Server';

  @override
  String get serverHint =>
      'Die Adresse des Servers, der deine Listen speichert. Ändere sie nur, wenn du einen eigenen betreibst.';

  @override
  String get serverUseDefault => 'Standard';

  @override
  String get serverInvalid => 'Gib eine Adresse ein, die mit https:// beginnt';

  @override
  String get serverUnreachable =>
      'Unter dieser Adresse antwortet kein Server dieser App';

  @override
  String get serverSwitch => 'Wechseln';

  @override
  String get serverSwitchWarning =>
      'Beim Wechsel wirst du abgemeldet und die Listen werden von diesem Gerät entfernt. Die Listen eines Kontos bleiben auf dem alten Server, die eines Gasts gehen verloren.';

  @override
  String get accountDelete => 'Konto löschen';

  @override
  String get accountDeleteWarning =>
      'Damit werden dein Konto, dein Einkaufsverlauf und alle Körbe und Läden gelöscht, die nur du nutzt. Geteilte Körbe und Läden bleiben für die anderen Mitglieder erhalten. Das lässt sich nicht rückgängig machen.';
}
