import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:seldon/l10n/app_localizations.dart';
import 'package:seldon/models/whats_new.dart';
import 'package:seldon/widgets/whats_new_sheet.dart';

const _source = '''
{"entries": [
  {"release": "1.1.0+3", "icon": "sort", "action": "none",
   "en": {"title": "Old", "text": "old."}, "de": {"title": "Alt", "text": "alt."}},
  {"release": null, "icon": "edit", "action": "settings",
   "en": {"title": "A", "text": "one."}, "de": {"title": "A", "text": "eins."}},
  {"release": "1.2.0+4", "icon": "restore", "action": "none",
   "en": {"title": "Four", "text": "four."}, "de": {"title": "Vier", "text": "vier."}},
  {"release": null, "icon": "widgets", "action": "none",
   "en": {"title": "B", "text": "two."}, "de": {"title": "B", "text": "zwei."}}
]}
''';

void main() {
  final whatsNew = parseWhatsNew(
    File('assets/whats_new.json').readAsStringSync(),
  );
  final languages = AppLocalizations.supportedLocales
      .map((locale) => locale.languageCode)
      .toSet();

  test('every entry is in every language, with a known icon', () {
    for (final entry in whatsNew.entries) {
      expect(entry.texts.keys.toSet(), languages, reason: entry.icon);
      expect(whatsNewIcons, contains(entry.icon), reason: entry.icon);
    }
  });

  test('every release is a full version, as `task release:app` writes it', () {
    for (final entry in whatsNew.entries) {
      if (entry.release case final release?) {
        expect(versionCode(release), isNotNull, reason: release);
      }
    }
  });

  test('the store notes fit the stores\' 500 characters', () {
    final groups = [
      whatsNew.unreleased,
      for (final release in whatsNew.releases) release.entries,
    ];
    for (final entries in groups) {
      for (final language in languages) {
        expect(
          '${storeChangelog(entries, language)}\n'.length,
          lessThanOrEqualTo(500),
          reason: language,
        );
      }
    }
  });

  test('released entries are grouped by release, newest first', () {
    final parsed = parseWhatsNew(_source);

    expect(parsed.releases.map((release) => release.code), [4, 3]);
    expect(parsed.unreleased.map((entry) => entry.icon), ['edit', 'widgets']);
    expect(parsed.unreleased.first.action, WhatsNewAction.settings);
    expect(storeChangelog(parsed.unreleased, 'de'), '• A: eins.\n• B: zwei.');
    expect(parsed.unreleased.first.textFor('fr').text, 'one.');
  });

  test('releasing assigns only the unreleased entries', () {
    final released = parseWhatsNew(withReleaseFilledIn(_source, '1.3.0+5'));

    expect(released.unreleased, isEmpty);
    expect(released.releases.map((release) => release.code), [5, 4, 3]);
    expect(released.releases.first.entries.map((entry) => entry.release), [
      '1.3.0+5',
      '1.3.0+5',
    ]);
    expect(
      withReleaseFilledIn(_source, '1.3.0+5'),
      endsWith('\n'),
      reason: 'keeps the file ending in a newline',
    );
    expect(
      () => jsonDecode(withReleaseFilledIn(_source, '1.3.0+5')),
      returnsNormally,
    );
  });
}
