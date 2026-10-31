import 'dart:convert';

/// What the app can open from an entry of "What's new". Only these, so every entry
/// works offline and leads nowhere unexpected.
enum WhatsNewAction {
  none,
  basketSheet,
  shopSheet,
  recentlyRemoved,
  settings,
  tutorial,
}

/// The build number of `X.Y.Z+code`, null for anything else.
int? versionCode(String version) {
  final match = RegExp(r'^\d+\.\d+\.\d+\+(\d+)$').firstMatch(version);
  return match == null ? null : int.parse(match.group(1)!);
}

class WhatsNewText {
  final String title;
  final String text;

  const WhatsNewText(this.title, this.text);
}

class WhatsNewEntry {
  /// The version it came with, e.g. `1.2.0+4`; null until `task release:app` fills it in.
  final String? release;
  final String icon;
  final WhatsNewAction action;
  final Map<String, WhatsNewText> texts;

  const WhatsNewEntry({
    this.release,
    required this.icon,
    required this.action,
    required this.texts,
  });

  int? get code => release == null ? null : versionCode(release!);

  WhatsNewText textFor(String language) => texts[language] ?? texts['en']!;
}

class WhatsNewRelease {
  final int code;
  final List<WhatsNewEntry> entries;

  const WhatsNewRelease(this.code, this.entries);
}

/// `assets/whats_new.json`: one flat list, so a feature only adds an entry, and the
/// release it ends up in is decided when releasing.
class WhatsNew {
  final List<WhatsNewEntry> entries;

  const WhatsNew(this.entries);

  List<WhatsNewEntry> get unreleased => [
    for (final entry in entries)
      if (entry.release == null) entry,
  ];

  /// Newest first; unreleased entries are never shown.
  List<WhatsNewRelease> get releases {
    final byCode = <int, List<WhatsNewEntry>>{};
    for (final entry in entries) {
      final code = entry.code;
      if (code != null) (byCode[code] ??= []).add(entry);
    }
    return [
      for (final code in byCode.keys.toList()..sort((a, b) => b - a))
        WhatsNewRelease(code, byCode[code]!),
    ];
  }
}

WhatsNew parseWhatsNew(String source) => WhatsNew([
  for (final entry in _entriesOf(jsonDecode(source) as Map<String, dynamic>))
    _entry(entry),
]);

String storeChangelog(List<WhatsNewEntry> entries, String language) => [
  for (final entry in entries)
    '• ${entry.textFor(language).title}: ${entry.textFor(language).text}',
].join('\n');

String withReleaseFilledIn(String source, String version) {
  final json = jsonDecode(source) as Map<String, dynamic>;
  for (final entry in _entriesOf(json)) {
    entry['release'] ??= version;
  }
  return '${const JsonEncoder.withIndent('  ').convert(json)}\n';
}

Iterable<Map<String, dynamic>> _entriesOf(Map<String, dynamic> json) =>
    (json['entries'] as List<dynamic>).cast<Map<String, dynamic>>();

WhatsNewEntry _entry(Map<String, dynamic> json) => WhatsNewEntry(
  release: json['release'] as String?,
  icon: json['icon'] as String,
  action: WhatsNewAction.values.byName(json['action'] as String),
  texts: {
    for (final MapEntry(:key, :value) in json.entries)
      if (value is Map<String, dynamic>)
        key: WhatsNewText(value['title'] as String, value['text'] as String),
  },
);
