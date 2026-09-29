# Datenschutzerklärung

Entwurf für den Betrieb einer Instanz dieser App, abgeleitet aus dem, was die Software
tatsächlich speichert. Alles in `[eckigen Klammern]` ist je Betreiber auszufüllen; vor der
Veröffentlichung prüfen (lassen). Die fertige Seite wird unter `legal.privacy_urls` in der
Backend-Konfiguration verlinkt; die englische Fassung steht in `privacy-policy.md`.

---

## 1. Verantwortlicher

[Name]
[Anschrift]
E-Mail: [E-Mail]

## 2. Welche Daten wir verarbeiten und wozu

### Nutzung ohne Konto (Gast)

Beim ersten Start legt die App ein Gastkonto an, damit Listen gespeichert und
synchronisiert werden können. Dabei speichern wir eine zufällige Kennung, den Gerätenamen
und den Zeitpunkt der letzten Nutzung. Gastkonten löschen wir automatisch, wenn die App
90 Tage lang nicht genutzt wurde.

### Konto

Für ein Konto speichern wir Ihre E-Mail-Adresse und die Anmeldedaten, die Sie einrichten:
ein Passwort (nur als Hash), das Geheimnis Ihrer Authenticator-App, Passkeys bzw.
Sicherheitsschlüssel (nur deren öffentliche Schlüssel) und Wiederherstellungscodes (nur als
Hash). Melden Sie sich über [OIDC-Anbieter] an, erhalten wir von dort eine Kennung, Ihre
E-Mail-Adresse und ein Token, mit dem wir täglich prüfen, ob die Anmeldung dort noch gültig
ist. Für jedes angemeldete Gerät speichern wir den Gerätenamen sowie wann es angemeldet
und zuletzt genutzt wurde; Sie sehen und beenden diese Sitzungen in den Kontoeinstellungen.

Zur Bestätigung Ihrer E-Mail-Adresse, beim Ändern der E-Mail-Adresse und zum Zurücksetzen
des Zugangs senden wir Ihnen Codes per E-Mail; nach einer Änderung informieren wir die
bisherige Adresse. Ihre E-Mail-Adresse können Sie in den Kontoeinstellungen ändern.

### Listen, Geschäfte und Einkaufsverlauf

Wir speichern Ihre Listen, Geschäfte und Artikel sowie, wann Sie welchen Artikel in
welchem Geschäft abgehakt haben. Aus diesem Einkaufsverlauf berechnet die App die übliche
Reihenfolge, in der Artikel in einem Geschäft gekauft werden, und sortiert die Liste danach.
Das ist die Kernfunktion der App.

### Teilen

Wenn Sie eine Liste oder ein Geschäft teilen, sehen alle Mitglieder deren Inhalt und die
E-Mail-Adressen der anderen Mitglieder. Die Reihenfolge eines geteilten Geschäfts wird aus
dem Einkaufsverlauf aller Mitglieder berechnet. Hinzufügen lassen sich nur Personen mit
bestätigter E-Mail-Adresse.

### Sicherheit und Betrieb

Um Anmeldeversuche zu begrenzen, verarbeiten wir Ihre IP-Adresse kurzzeitig im
Arbeitsspeicher; gespeichert wird sie dabei nicht. [Unser Webserver / Reverse Proxy
protokolliert Zugriffe mit IP-Adresse, Zeitpunkt und angefragter Adresse und löscht diese
Protokolle nach [14] Tagen.]

## 3. Rechtsgrundlagen

- Konto, Listen, Teilen, Einkaufsreihenfolge und E-Mails: Art. 6 Abs. 1 lit. b DSGVO
  (Bereitstellung der App, die Sie nutzen möchten).
- Ratenbegrenzung und Protokolle: Art. 6 Abs. 1 lit. f DSGVO (unser berechtigtes
  Interesse an einem sicheren Betrieb).

## 4. Speicherung auf Ihrem Gerät

Die App speichert auf Ihrem Gerät nur, was sie zum Funktionieren braucht: Ihr
Sitzungstoken, eine Geräte-Kennung, eine Offline-Kopie Ihrer Listen, Ihre Sprache und
diese Links. Das ist nach § 25 Abs. 2 Nr. 2 TDDDG ohne Einwilligung zulässig. Wir
verwenden keine Cookies, keine Analyse- oder Tracking-Werkzeuge und laden keine Inhalte
von Dritten, auch keine Schriftarten.

## 5. Empfänger

- [Hosting-Anbieter, Sitz], der die Server für uns betreibt (Auftragsverarbeitung).
- [E-Mail-Versanddienst, Sitz], der unsere E-Mails zustellt (Auftragsverarbeitung).
- [OIDC-Anbieter], wenn Sie sich darüber anmelden.

Eine Übermittlung in Länder außerhalb der EU findet nicht statt.

## 6. Speicherdauer

- Sitzungen: bis zur Abmeldung, sonst 90 Tage nach der letzten Nutzung.
- Gastkonten: 90 Tage nach der letzten Nutzung.
- Konten mit allen Listen, Einkaufsverlauf und Anmeldedaten: bis Sie Ihr Konto in den
  Kontoeinstellungen löschen oder die Löschung verlangen. Listen und Geschäfte, die Sie mit anderen teilen, bleiben für die anderen
  Mitglieder erhalten; Ihr Einkaufsverlauf wird gelöscht.
- Codes aus E-Mails: nach spätestens 30 Minuten.

## 7. Ihre Rechte

Sie haben das Recht auf Auskunft (Art. 15), Berichtigung (Art. 16), Löschung (Art. 17),
Einschränkung der Verarbeitung (Art. 18), Datenübertragbarkeit (Art. 20) und Widerspruch
gegen Verarbeitungen auf Grundlage berechtigter Interessen (Art. 21). Schreiben Sie dazu
an [E-Mail]. Ihre E-Mail-Adresse ändern und Ihr Konto löschen können Sie auch selbst in
den Kontoeinstellungen der App.

Sie können sich außerdem bei einer Datenschutz-Aufsichtsbehörde beschweren, etwa bei
[zuständige Landesbehörde].

## 8. Pflicht zur Bereitstellung

Ohne E-Mail-Adresse und Anmeldedaten können wir kein Konto anlegen; die App lässt sich
dann nur als Gast auf einem Gerät nutzen.

Stand: [Datum]
