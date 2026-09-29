# Verzeichnis von Verarbeitungstätigkeiten (Art. 30 DSGVO)

Vorlage für den Betrieb einer Instanz dieser App. Alles in `[eckigen Klammern]` ist je
Betreiber auszufüllen. Stand der Angaben zur Software: siehe Git-Historie dieser Datei;
bei Änderungen an Datenmodell, Aufbewahrung oder Diensten mit aktualisieren.

## Verantwortlicher

- Name, Anschrift: [Name, Anschrift]
- Kontakt: [E-Mail]
- Datenschutzbeauftragter: keiner (nicht erforderlich, Art. 37 DSGVO / § 38 BDSG)

## Übergreifend

- **Betroffene:** Nutzer der App (Gäste, Konten mit E-Mail und Passwort bzw. Passkey,
  Konten über einen OIDC-Anbieter); Personen, mit denen Listen geteilt werden.
- **Empfänger:** [Hosting-Anbieter, falls extern, mit AV-Vertrag nach Art. 28],
  [E-Mail-Versanddienst, falls extern, mit AV-Vertrag], [OIDC-Anbieter, z. B. eigenes
  Authentik]. Mitglieder einer geteilten Liste sehen deren Inhalt und die E-Mail-Adressen
  der anderen Mitglieder.
- **Drittlandübermittlung:** keine. Die Web-App lädt keine Ressourcen von Dritten
  (Schrift und Rendering-Engine werden selbst ausgeliefert).
- **Endgerät (§ 25 TDDDG):** Sitzungstoken, Geräte-ID, Offline-Kopie der Listen,
  Sprach- und Profil-Cache sowie Links zu Impressum/Datenschutz im Gerätespeicher
  (Secure Storage bzw. IndexedDB). Nur unbedingt erforderlich für den gewünschten Dienst,
  daher keine Einwilligung. Keine Cookies, keine Analyse, kein Tracking.

## Verarbeitungstätigkeiten

### 1. Nutzerkonto und Anmeldung

- **Zweck:** Konto anlegen, anmelden, Geräte verwalten, Konto absichern.
- **Rechtsgrundlage:** Art. 6 Abs. 1 lit. b DSGVO (Nutzungsvertrag).
- **Daten:** E-Mail-Adresse und Bestätigungsstatus, Passwort-Hash (Argon2id),
  TOTP-Geheimnis, Hashes der Wiederherstellungscodes, Passkey-Daten (öffentlicher
  Schlüssel, Name, letzte Nutzung), OIDC-Kennung (Aussteller, Subject) und
  verschlüsseltes Refresh-Token, Sitzungen (Hash des Tokens, Gerätename, erstellt,
  zuletzt genutzt), Anzeigesprache, Erstellungszeitpunkt.
- **Löschung:**
  - Sitzungen nach 90 Tagen ohne Nutzung, sonst beim Abmelden oder Widerrufen.
  - Offene Anmelde-, Registrierungs-, Rücksetz- und Adressänderungsschritte nach ihrem
    Ablauf (Minuten).
  - Gastkonten automatisch, sobald ihre letzte Sitzung abgelaufen ist.
  - Konten durch den Nutzer in den Kontoeinstellungen oder auf Anfrage an [E-Mail]; alle
    zugehörigen Daten werden mitgelöscht. Die E-Mail-Adresse ändert der Nutzer selbst
    (Art. 16).

### 2. Einkaufslisten, Geschäfte und Synchronisation

- **Zweck:** Listen und Geschäfte speichern und zwischen Geräten abgleichen.
- **Rechtsgrundlage:** Art. 6 Abs. 1 lit. b DSGVO.
- **Daten:** Namen von Listen und Geschäften, Artikel mit Zeitpunkten, Änderungsprotokoll
  je Nutzer (Momentaufnahmen der Listen), verarbeitete Befehle (zur Vermeidung doppelter
  Ausführung).
- **Löschung:** mit dem Konto. Listen und Geschäfte, die niemandem mehr gehören, werden
  als gelöscht markiert.

### 3. Teilen

- **Zweck:** Listen und Geschäfte gemeinsam nutzen.
- **Rechtsgrundlage:** Art. 6 Abs. 1 lit. b DSGVO.
- **Daten:** Mitgliedschaften; die bestätigte E-Mail-Adresse, über die jemand hinzugefügt
  wird; Vorschläge aus bestehenden gemeinsamen Mitgliedschaften.
- **Löschung:** beim Verlassen bzw. Entfernen, sonst mit dem Konto.

### 4. Gelernte Einkaufsreihenfolge

- **Zweck:** Listen je Geschäft in der üblichen Einkaufsreihenfolge sortieren.
- **Rechtsgrundlage:** Art. 6 Abs. 1 lit. b DSGVO (Kernfunktion der App).
- **Daten:** Einkaufsverlauf (wer hat welchen Artikel aus welcher Liste in welchem
  Geschäft wann abgehakt). Die daraus berechnete Reihenfolge gilt für alle Mitglieder
  eines Geschäfts.
- **Löschung:** mit dem Konto, beim Löschen eines Artikels aus dem Verlauf, mit der Liste.

### 5. E-Mail-Versand

- **Zweck:** Bestätigungscodes bei Registrierung, Änderung der E-Mail-Adresse und
  Passwort-Rücksetzung; Hinweis bei bereits bestehendem Konto und an die bisherige Adresse
  nach einer Änderung.
- **Rechtsgrundlage:** Art. 6 Abs. 1 lit. b DSGVO.
- **Daten:** E-Mail-Adresse, Code, Sprache.
- **Empfänger:** [E-Mail-Versanddienst].
- **Löschung:** Codes nach Ablauf (30 Minuten); Versandprotokolle beim Dienst: [Frist].

### 6. Sicherheit und Betrieb

- **Zweck:** Missbrauch abwehren (Ratenbegrenzung), Fehler finden.
- **Rechtsgrundlage:** Art. 6 Abs. 1 lit. f DSGVO (berechtigtes Interesse am sicheren
  Betrieb).
- **Daten:** IP-Adresse (nur im Arbeitsspeicher für die Ratenbegrenzung der
  Anmeldeschnittstellen, nicht gespeichert); Anwendungsprotokolle ohne Anfrageinhalte;
  Protokolle des Reverse Proxys: [Umfang].
- **Löschung:** Ratenbegrenzung nach Minuten; Protokolle nach [z. B. 14] Tagen.

## Technische und organisatorische Maßnahmen (Art. 32)

- Transportverschlüsselung (HTTPS) für App, Schnittstelle und E-Mail-Versand:
  [Reverse Proxy / Zertifikat].
- Anmeldung nur mit zweitem Faktor (Authenticator-App, Passkey oder Sicherheitsschlüssel)
  oder mit Passkey allein; Passwörter mit Argon2id gehasht.
- Sitzungstoken und Wiederherstellungscodes nur als Hash gespeichert; OIDC-Refresh-Tokens
  mit AES-GCM verschlüsselt. TOTP-Geheimnisse liegen unverschlüsselt in der Datenbank und
  sind nur durch deren Zugriffsschutz gesichert.
- Ratenbegrenzung der Anmeldeschnittstellen; begrenzte Fehlversuche bei Codes.
- Zugriff auf Listen und Geschäfte nur für deren Mitglieder.
- Datenbank nicht öffentlich erreichbar: [Netzwerk-/Firewall-Konfiguration].
- Backups: [Ort, Verschlüsselung, Aufbewahrung].
- Zugriff auf Server und Datenbank: [wer].
