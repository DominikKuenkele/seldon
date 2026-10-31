import 'package:flutter_test/flutter_test.dart';
import 'package:seldon/services/whats_new_service.dart';

import '../support/fakes.dart';

const _releases = '''
{"entries": [
  {"release": "1.0.0+3", "icon": "sort", "action": "none",
    "en": {"title": "Three", "text": "."}, "de": {"title": "Drei", "text": "."}},
  {"release": "1.1.0+4", "icon": "edit", "action": "none",
    "en": {"title": "Four", "text": "."}, "de": {"title": "Vier", "text": "."}},
  {"release": "1.2.0+5", "icon": "sort", "action": "none",
    "en": {"title": "Five", "text": "."}, "de": {"title": "Fünf", "text": "."}},
  {"release": null, "icon": "widgets", "action": "none",
    "en": {"title": "Next", "text": "."}, "de": {"title": "Nächste", "text": "."}}
]}
''';

void main() {
  late InMemoryKeyValueStore storage;
  var now = DateTime(2026, 11, 1);

  setUp(() {
    storage = InMemoryKeyValueStore();
    now = DateTime(2026, 11, 1);
  });

  WhatsNewService opened(int code) => WhatsNewService(
    storage: storage,
    loadReleases: () async => _releases,
    currentCode: code,
    now: () => now,
  );

  Future<List<int>> unreadAfter(int code, {bool existingUser = true}) async {
    final whatsNew = opened(code);
    await whatsNew.load(existingUser: existingUser);
    return [for (final release in whatsNew.unread) release.code];
  }

  test('a fresh install has nothing new', () async {
    expect(await unreadAfter(5, existingUser: false), isEmpty);
    expect(await unreadAfter(5), isEmpty);
  });

  test('an update shows every release since the last one opened', () async {
    await unreadAfter(3, existingUser: false);

    expect(await unreadAfter(5), [5, 4]);
  });

  test('stays until read', () async {
    await unreadAfter(3, existingUser: false);
    expect(await unreadAfter(4), [4]);
    expect(await unreadAfter(4), [4]);

    final whatsNew = opened(4);
    await whatsNew.load(existingUser: true);
    await whatsNew.markRead();

    expect(await unreadAfter(4), isEmpty);
  });

  test('goes away by itself after two weeks', () async {
    await unreadAfter(3, existingUser: false);
    expect(await unreadAfter(4), [4]);

    now = now.add(const Duration(days: 15));

    expect(await unreadAfter(4), isEmpty);
    expect(await unreadAfter(5), [5], reason: 'the next update counts again');
  });

  test(
    'an update from before "What\'s new" shows the current release',
    () async {
      expect(await unreadAfter(5), [5]);
    },
  );

  test(
    'all releases stay readable from the settings, but nothing unreleased',
    () async {
      final whatsNew = opened(6);
      await whatsNew.load(existingUser: false);

      expect(whatsNew.all.map((release) => release.code), [5, 4, 3]);
    },
  );

  test('a newer update gets its own two weeks', () async {
    await unreadAfter(3, existingUser: false);
    expect(await unreadAfter(4), [4]);

    now = now.add(const Duration(days: 13));
    expect(await unreadAfter(5), [5, 4]);
    now = now.add(const Duration(days: 10));

    expect(await unreadAfter(5), [5, 4]);
  });

  test('a release that isn\'t a version is left out', () async {
    final whatsNew = WhatsNewService(
      storage: storage,
      loadReleases: () async => _releases.replaceFirst('1.2.0+5', '1.2.0'),
      currentCode: 5,
      now: () => now,
    );
    await whatsNew.load(existingUser: false);

    expect(whatsNew.all.map((release) => release.code), [4, 3]);
  });

  test('loading after the screen is gone is harmless', () async {
    final whatsNew = opened(5)..dispose();

    await whatsNew.load(existingUser: true);
  });
}
