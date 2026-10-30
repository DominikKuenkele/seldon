{% set missing = "[bitte ergänzen]" -%}
# Verzeichnis von Verarbeitungstätigkeiten (Art. 30 DSGVO)

Erzeugt aus der Konfiguration dieser Instanz. Bei Änderungen an Konfiguration oder Software
neu erzeugen: `seldon --config-file <Datei> --legal-record`. Stand: {{ operator.last_updated }}

## Verantwortlicher

- Name, Anschrift: {{ operator.name }}, {{ operator.address | join(", ") }}
- Kontakt: {{ operator.email }}
- Datenschutzbeauftragter: keiner (nicht erforderlich, Art. 37 DSGVO / § 38 BDSG)

## Übergreifend

- **Betroffene:** Nutzer der App (Gäste, Konten mit E-Mail und Passwort bzw. Passkey
  {%- if oidc_providers %}, Konten über {{ oidc_providers | join(", ") }}{% endif %});
  Personen, mit denen Listen geteilt werden.
- **Empfänger:**
  - Hosting: {{ operator.hosting_provider or "selbst betrieben" }}
  - E-Mail-Versand: {{ operator.email_provider or "selbst betrieben" }}
{% for provider in oidc_providers %}
  - Anmeldung: {{ provider }}
{% endfor %}
{% if telemetry %}
  - Observability-Stack: {{ operator.observability_provider or "selbst betrieben" }}
{% endif %}

  Externe Dienstleister nur mit AV-Vertrag nach Art. 28. Mitglieder einer geteilten Liste
  sehen deren Inhalt und die E-Mail-Adressen der anderen Mitglieder.
- **Drittlandübermittlung:** keine. Die Web-App lädt keine Ressourcen von Dritten
  (Schrift und Rendering-Engine werden selbst ausgeliefert).
- **Endgerät (§ 25 TDDDG):** Sitzungstoken, Geräte-ID, Offline-Kopie der Listen, Sprach-
  und Profil-Cache sowie Impressum und Datenschutzerklärung im Gerätespeicher (Secure
  Storage bzw. IndexedDB). Nur unbedingt erforderlich für den gewünschten Dienst, daher keine
  Einwilligung. Keine Cookies, keine Analyse, kein Tracking.

## Verarbeitungstätigkeiten

### 1. Nutzerkonto und Anmeldung

- **Zweck:** Konto anlegen, anmelden, Geräte verwalten, Konto absichern.
- **Rechtsgrundlage:** Art. 6 Abs. 1 lit. b DSGVO (Nutzungsvertrag).
- **Daten:** E-Mail-Adresse und Bestätigungsstatus, Passwort-Hash (Argon2id),
  TOTP-Geheimnis, Hashes der Wiederherstellungscodes, Passkey-Daten (öffentlicher
  Schlüssel, Name, letzte Nutzung){% if oidc_providers %}, OIDC-Kennung (Aussteller,
  Subject) und verschlüsseltes Refresh-Token{% endif %}, Sitzungen (Hash des Tokens,
  Gerätename, App-Plattform und -Version, erstellt, zuletzt genutzt), Anzeigesprache, Erstellungszeitpunkt.
- **Löschung:**
  - Sitzungen nach {{ session_days }} Tagen ohne Nutzung, sonst beim Abmelden oder
    Widerrufen.
  - Offene Anmelde-, Registrierungs-, Rücksetz- und Adressänderungsschritte nach ihrem
    Ablauf (höchstens {{ code_minutes }} Minuten).
  - Gastkonten automatisch, sobald ihre letzte Sitzung abgelaufen ist.
  - Konten durch den Nutzer in den Kontoeinstellungen oder auf Anfrage an
    {{ operator.email }}; alle zugehörigen Daten werden mitgelöscht. Die E-Mail-Adresse
    ändert der Nutzer selbst (Art. 16).

### 2. Einkaufslisten, Geschäfte und Synchronisation

- **Zweck:** Listen und Geschäfte speichern und zwischen Geräten abgleichen.
- **Rechtsgrundlage:** Art. 6 Abs. 1 lit. b DSGVO.
- **Daten:** Namen von Listen und Geschäften, Artikel mit Zeitpunkten, Änderungsprotokoll je
  Nutzer (Momentaufnahmen der Listen), verarbeitete Befehle (zur Vermeidung doppelter
  Ausführung).
- **Löschung:** mit dem Konto. Listen und Geschäfte, die niemandem mehr gehören, werden als
  gelöscht markiert.

### 3. Teilen

- **Zweck:** Listen und Geschäfte gemeinsam nutzen.
- **Rechtsgrundlage:** Art. 6 Abs. 1 lit. b DSGVO.
- **Daten:** Mitgliedschaften; die bestätigte E-Mail-Adresse, über die jemand hinzugefügt
  wird; Vorschläge aus bestehenden gemeinsamen Mitgliedschaften.
- **Löschung:** beim Verlassen bzw. Entfernen, sonst mit dem Konto.

### 4. Gelernte Einkaufsreihenfolge

- **Zweck:** Listen je Geschäft in der üblichen Einkaufsreihenfolge sortieren.
- **Rechtsgrundlage:** Art. 6 Abs. 1 lit. b DSGVO (Kernfunktion der App).
- **Daten:** Einkaufsverlauf (wer hat welchen Artikel aus welcher Liste in welchem Geschäft
  wann abgehakt). Die daraus berechnete Reihenfolge gilt für alle Mitglieder eines
  Geschäfts.
- **Löschung:** mit dem Konto, beim Löschen eines Artikels aus dem Verlauf, mit der Liste.

### 5. E-Mail-Versand

- **Zweck:** Bestätigungscodes bei Registrierung, Änderung der E-Mail-Adresse und
  Passwort-Rücksetzung; Hinweis bei bereits bestehendem Konto und an die bisherige Adresse
  nach einer Änderung.
- **Rechtsgrundlage:** Art. 6 Abs. 1 lit. b DSGVO.
- **Daten:** E-Mail-Adresse, Code, Sprache.
- **Empfänger:** {{ operator.email_provider or "eigener Mailserver" }}.
- **Löschung:** Codes nach {{ code_minutes }} Minuten; Versandprotokolle:
  {{ operator.record.email_log_retention or missing }}.

### 6. Sicherheit und Betrieb

- **Zweck:** Missbrauch abwehren (Ratenbegrenzung){% if telemetry %}, Betrieb überwachen,
  Fehler finden{% endif %}.
- **Rechtsgrundlage:** Art. 6 Abs. 1 lit. f DSGVO (berechtigtes Interesse am sicheren und
  funktionierenden Betrieb).
- **Daten:**
  - IP-Adresse, nur im Arbeitsspeicher für die Ratenbegrenzung der Anmeldeschnittstellen,
    nicht gespeichert.
{% if telemetry %}
  - Betriebsprotokolle und Traces (OpenTelemetry): pseudonyme Nutzerkennung, Zeitpunkt, Art
    der Aktion (Route, Befehlsart), Ergebnis- und Fehlercodes, Laufzeiten, eine zufällige
    Referenz je Anfrage und Befehl; genutzter Anmeldedienst, Art versendeter E-Mails,
    Beginn, Dauer und Ende von Live-Update-Verbindungen, Anzahl benachrichtigter Geräte.
    Keine IP-Adressen, E-Mail-Adressen, Passwörter, Codes, Artikel- oder Listennamen;
    Anfrageinhalte nur auf Protokollstufe `debug`, die im Betrieb nicht verwendet wird.
  - Kennzahlen ohne Personenbezug (Anzahl und Dauer je Route, Befehlsart, Ergebnis und
    Fehlercode; Datenbank- und Verbindungsauslastung, Tabellengrößen, Versand- und
    Wartungsergebnisse).
{% endif %}
{% if operator.reverse_proxy_logs %}
  - Protokolle des Reverse Proxys: IP-Adresse, Zeitpunkt und angefragte Adresse.
{% endif %}
{% if telemetry %}
- **Empfänger:** Observability-Stack, {{ operator.observability_provider or "selbst betrieben" }};
  Zugriff auf Grafana: {{ operator.record.grafana_access or missing }}.
{% endif %}
- **Löschung:** Ratenbegrenzung nach Minuten{% if telemetry or operator.reverse_proxy_logs %};
  Protokolle{% if telemetry %}, Traces und Kennzahlen{% endif %} nach
  {{ operator.log_retention_days }} Tagen, also auch Einträge gelöschter Konten spätestens
  dann{% endif %}.

## Technische und organisatorische Maßnahmen (Art. 32)

- Transportverschlüsselung (HTTPS) für App, Schnittstelle und E-Mail-Versand:
  {{ operator.record.transport_encryption or missing }}.
- Anmeldung nur mit zweitem Faktor (Authenticator-App, Passkey oder Sicherheitsschlüssel)
  oder mit Passkey allein; Passwörter mit Argon2id gehasht.
- Sitzungstoken und Wiederherstellungscodes nur als Hash gespeichert{% if oidc_providers %};
  OIDC-Refresh-Tokens mit AES-GCM verschlüsselt{% endif %}. TOTP-Geheimnisse liegen
  unverschlüsselt in der Datenbank und sind nur durch deren Zugriffsschutz gesichert.
- Ratenbegrenzung der Anmeldeschnittstellen; begrenzte Fehlversuche bei Codes.
- Zugriff auf Listen und Geschäfte nur für deren Mitglieder.
- Netzwerk und Datenbankzugriff: {{ operator.record.network or missing }}.
{% if telemetry %}
- Betriebsprotokolle und Traces enthalten keine Argumente von Anfragen (keine
  E-Mail-Adressen, Passwörter oder Codes); im Betrieb Protokollstufe `info`.
{% endif %}
- Backups: {{ operator.record.backups or missing }}.
- Zugriff auf Server und Datenbank: {{ operator.record.server_access or missing }}.
