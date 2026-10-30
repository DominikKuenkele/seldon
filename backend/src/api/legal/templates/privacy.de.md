# Datenschutzerklärung

## 1. Verantwortlicher

{{ operator.name }}  
{% for line in operator.address %}
{{ line }}  
{% endfor %}
E-Mail: [{{ operator.email }}](mailto:{{ operator.email }})

## 2. Welche Daten wir verarbeiten und wozu

### Nutzung ohne Konto (Gast)

Beim ersten Start legt die App ein Gastkonto an, damit Listen gespeichert und
synchronisiert werden können. Dabei speichern wir eine zufällige Kennung, den Gerätenamen,
die App-Version und den Zeitpunkt der letzten Nutzung. Gastkonten löschen wir automatisch, wenn die App
{{ session_days }} Tage lang nicht genutzt wurde.

### Konto

Für ein Konto speichern wir Ihre E-Mail-Adresse und die Anmeldedaten, die Sie einrichten:
ein Passwort (nur als Hash), das Geheimnis Ihrer Authenticator-App, Passkeys bzw.
Sicherheitsschlüssel (nur deren öffentliche Schlüssel) und Wiederherstellungscodes (nur als
Hash).
{% if oidc_providers %}
Melden Sie sich über {{ oidc_providers | join(" oder ") }} an, erhalten wir von dort eine
Kennung, Ihre E-Mail-Adresse und ein Token, mit dem wir täglich prüfen, ob die Anmeldung
dort noch gültig ist.
{% endif %}
Für jedes angemeldete Gerät speichern wir den Gerätenamen, die App-Version sowie wann es
angemeldet und zuletzt genutzt wurde; Sie sehen und beenden diese Sitzungen in den Kontoeinstellungen.

Zur Bestätigung Ihrer E-Mail-Adresse, beim Ändern der E-Mail-Adresse und zum Zurücksetzen
des Zugangs senden wir Ihnen Codes per E-Mail; nach einer Änderung informieren wir die
bisherige Adresse. Ihre E-Mail-Adresse können Sie in den Kontoeinstellungen ändern.

### Listen, Geschäfte und Einkaufsverlauf

Wir speichern Ihre Listen, Geschäfte und Artikel sowie, wann Sie welchen Artikel in
welchem Geschäft abgehakt haben. Aus diesem Einkaufsverlauf berechnet die App die übliche
Reihenfolge, in der Artikel in einem Geschäft gekauft werden, und sortiert die Liste danach.
Das ist die Kernfunktion der App.

Ein Geschäft kann einen Standort haben (Breiten- und Längengrad, von Ihnen aus Ihrer aktuellen
Position gesetzt). Er wird beim Geschäft gespeichert und ist nur für dessen Mitglieder sichtbar;
die App vergleicht ihn auf Ihrem Gerät mit Ihrer Position, die nie an uns gesendet wird. Sie
können ihn jederzeit entfernen.

### Teilen

Wenn Sie eine Liste oder ein Geschäft teilen, sehen alle Mitglieder deren Inhalt und die
E-Mail-Adressen der anderen Mitglieder. Die Reihenfolge eines geteilten Geschäfts wird aus
dem Einkaufsverlauf aller Mitglieder berechnet. Hinzufügen lassen sich nur Personen mit
bestätigter E-Mail-Adresse.

### Sicherheit und Betrieb

Um Anmeldeversuche zu begrenzen, verarbeiten wir Ihre IP-Adresse kurzzeitig im
Arbeitsspeicher; gespeichert wird sie dabei nicht.
{% if operator.reverse_proxy_logs %}
Unser Webserver protokolliert Zugriffe mit IP-Adresse, Zeitpunkt und angefragter Adresse
und löscht diese Protokolle nach {{ operator.log_retention_days }} Tagen.
{% endif %}
{% if telemetry %}

Um den Dienst zu betreiben und Fehler zu finden, zeichnet die App auf dem Server technische
Betriebsprotokolle und Ablaufverfolgungen (Traces) auf: Ihre Nutzerkennung (eine zufällige
ID, keine E-Mail-Adresse), Plattform und Version Ihrer App, wann Sie welche Art von Aktion
ausgeführt haben (z. B. „Artikel
abgehakt“), Fehlercodes und Laufzeiten. Dazu gehört auch, über welchen Anmeldedienst Sie
sich angemeldet haben, welche Art von E-Mail wir Ihnen geschickt haben (z. B. einen
Registrierungscode), wann und wie lange Ihre Geräte für Live-Aktualisierungen verbunden
waren und wie viele davon eine Änderung erhalten haben. Inhalte wie Artikelnamen,
E-Mail-Adressen, Passwörter oder Codes stehen darin nicht. Zusätzlich erfassen wir
Kennzahlen ohne Personenbezug, etwa wie lange Anfragen dauern, wie oft ein Fehler auftritt
oder wie groß die Datenbank ist.
{% if operator.observability_provider %}
Das Protokollsystem betreibt {{ operator.observability_provider }} für uns.
{% else %}
Das Protokollsystem betreiben wir selbst.
{% endif %}
Protokolle und Traces löschen wir nach {{ operator.log_retention_days }} Tagen.
{% endif %}

Bei einer Fehlermeldung zeigt die App eine Referenznummer; sie hilft uns, den Fehler zu
finden, und enthält selbst keine Daten über Sie.

## 3. Rechtsgrundlagen

- Konto, Listen, Teilen, Einkaufsreihenfolge und E-Mails: Art. 6 Abs. 1 lit. b DSGVO
  (Bereitstellung der App, die Sie nutzen möchten).
- Ratenbegrenzung{% if operator.reverse_proxy_logs or telemetry %} und Protokolle{% endif %}{% if telemetry %} samt Traces{% endif %}:
  Art. 6 Abs. 1 lit. f DSGVO (unser berechtigtes Interesse an einem sicheren und
  funktionierenden Betrieb).

## 4. Speicherung auf Ihrem Gerät

Die App speichert auf Ihrem Gerät nur, was sie zum Funktionieren braucht: Ihr
Sitzungstoken, eine Geräte-Kennung, eine Offline-Kopie Ihrer Listen, Ihre Sprache sowie
Impressum und Datenschutzerklärung. Das ist nach § 25 Abs. 2 Nr. 2 TDDDG ohne Einwilligung
zulässig. Wir verwenden keine Cookies, keine Analyse- oder Tracking-Werkzeuge und laden
keine Inhalte von Dritten, auch keine Schriftarten.

## 5. Empfänger

{% if operator.hosting_provider or operator.email_provider or (telemetry and operator.observability_provider) or oidc_providers %}
{% if operator.hosting_provider %}
- {{ operator.hosting_provider }}, der die Server für uns betreibt (Auftragsverarbeitung).
{% endif %}
{% if operator.email_provider %}
- {{ operator.email_provider }}, der unsere E-Mails zustellt (Auftragsverarbeitung).
{% endif %}
{% if telemetry and operator.observability_provider %}
- {{ operator.observability_provider }}, der unser Protokollsystem betreibt (Auftragsverarbeitung).
{% endif %}
{% for provider in oidc_providers %}
- {{ provider }}, wenn Sie sich darüber anmelden.
{% endfor %}
{% else %}
Wir betreiben Server und E-Mail-Versand selbst und geben keine Daten an andere weiter.
{% endif %}

Eine Übermittlung in Länder außerhalb der EU findet nicht statt.

## 6. Speicherdauer

- Sitzungen: bis zur Abmeldung, sonst {{ session_days }} Tage nach der letzten Nutzung.
- Gastkonten: {{ session_days }} Tage nach der letzten Nutzung.
- Konten mit allen Listen, Einkaufsverlauf und Anmeldedaten: bis Sie Ihr Konto in den
  Kontoeinstellungen löschen oder die Löschung verlangen. Listen und Geschäfte, die Sie mit
  anderen teilen, bleiben für die anderen Mitglieder erhalten; Ihr Einkaufsverlauf wird
  gelöscht.
- Codes aus E-Mails: nach spätestens {{ code_minutes }} Minuten.
{% if telemetry or operator.reverse_proxy_logs %}
- Protokolle{% if telemetry %} und Traces{% endif %}: {{ operator.log_retention_days }} Tage. Nach einer
  Kontolöschung verschwinden Ihre Einträge daraus also spätestens nach
  {{ operator.log_retention_days }} Tagen.
{% endif %}

## 7. Ihre Rechte

Sie haben das Recht auf Auskunft (Art. 15), Berichtigung (Art. 16), Löschung (Art. 17),
Einschränkung der Verarbeitung (Art. 18), Datenübertragbarkeit (Art. 20) und Widerspruch
gegen Verarbeitungen auf Grundlage berechtigter Interessen (Art. 21). Schreiben Sie dazu an
[{{ operator.email }}](mailto:{{ operator.email }}). Ihre E-Mail-Adresse ändern und Ihr
Konto löschen können Sie auch selbst in den Kontoeinstellungen der App.

Sie können sich außerdem bei einer Datenschutz-Aufsichtsbehörde beschweren, etwa bei
{{ operator.supervisory_authority }}.

## 8. Pflicht zur Bereitstellung

Ohne E-Mail-Adresse und Anmeldedaten können wir kein Konto anlegen; die App lässt sich
dann nur als Gast auf einem Gerät nutzen.

Stand: {{ operator.last_updated }}
