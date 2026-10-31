// Assigns every unreleased entry of assets/whats_new.json to a release and writes the
// stores' release notes from them: `dart run tool/release_notes.dart [--check] 1.2.0+4`,
// called by `task release:app`. `--check` only validates. Changes nothing when it fails.
import 'dart:io';

import 'package:seldon/models/whats_new.dart';

const _whatsNew = 'assets/whats_new.json';
const _storeLocales = {'en': 'en-US', 'de': 'de-DE'};
const _storeLimit = 500;

void main(List<String> args) {
  final checkOnly = args.contains('--check');
  final version = args.where((arg) => arg != '--check').single;
  final code = versionCode(version);
  if (code == null) {
    stderr.writeln('$version is no version like 1.2.0+4');
    exit(1);
  }
  final source = File(_whatsNew).readAsStringSync();
  final unreleased = parseWhatsNew(source).unreleased;
  if (unreleased.isEmpty) {
    stderr.writeln('$_whatsNew has no entry without a release to announce');
    exit(1);
  }
  final notes = {
    for (final MapEntry(key: language, value: locale) in _storeLocales.entries)
      locale: '${storeChangelog(unreleased, language)}\n',
  };
  for (final MapEntry(key: locale, value: text) in notes.entries) {
    if (text.length > _storeLimit) {
      stderr.writeln(
        '$locale: ${text.length} characters, the stores allow $_storeLimit',
      );
      exit(1);
    }
  }
  if (checkOnly) return;
  for (final MapEntry(key: locale, value: text) in notes.entries) {
    File('../fastlane/metadata/android/$locale/changelogs/$code.txt')
        .writeAsStringSync(text);
  }
  File(_whatsNew).writeAsStringSync(withReleaseFilledIn(source, version));
}
