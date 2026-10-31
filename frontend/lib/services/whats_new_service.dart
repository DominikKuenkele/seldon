import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_version.dart';
import '../models/whats_new.dart';
import 'key_value_store.dart';

/// After an update, the releases since the version last opened, until they're read or
/// [shownFor] has passed. Never on a fresh install: the tutorial is for that.
class WhatsNewService extends ChangeNotifier {
  WhatsNewService({
    this._storage = const SecureKeyValueStore(),
    Future<String> Function()? loadReleases,
    int? currentCode,
    DateTime Function()? now,
  }) : _loadReleases =
           loadReleases ?? (() => rootBundle.loadString(_releasesAsset)),
       _currentCode = currentCode ?? versionCode(appVersion)!,
       _now = now ?? DateTime.now;

  static const shownFor = Duration(days: 14);
  static const _releasesAsset = 'assets/whats_new.json';
  static const _seenCodeKey = 'whats_new_seen_code';
  static const _unreadSinceKey = 'whats_new_unread_since';

  final KeyValueStore _storage;
  final Future<String> Function() _loadReleases;
  final int _currentCode;
  final DateTime Function() _now;

  List<WhatsNewRelease> _all = [];
  List<WhatsNewRelease> _unread = [];
  bool _disposed = false;

  List<WhatsNewRelease> get all => _all;
  List<WhatsNewRelease> get unread => _unread;

  /// [existingUser]: an update from a version without "What's new" left no seen code;
  /// lists or a finished tutorial show it's no fresh install.
  Future<void> load({required bool existingUser}) async {
    try {
      _all = parseWhatsNew(await _loadReleases()).releases;
    } catch (error) {
      debugPrint('[WhatsNew] unreadable: $error');
      return;
    }
    final seen =
        int.tryParse(await _storage.read(_seenCodeKey) ?? '') ??
        (existingUser ? _currentCode - 1 : null);
    if (seen == null) return markRead();
    if (_currentCode <= seen) return;
    final since = await _unreadSince();
    final unread = [
      for (final release in _all)
        if (release.code > seen &&
            release.code <= _currentCode &&
            release.entries.isNotEmpty)
          release,
    ];
    final expired = _now().isAfter(since.add(shownFor));
    if (unread.isEmpty || expired) return markRead();
    _unread = unread;
    _notify();
  }

  // Kept per version, so a newer update gets its own two weeks.
  Future<DateTime> _unreadSince() async {
    final stored = (await _storage.read(_unreadSinceKey))?.split('@');
    final ms = stored?.length == 2 && stored!.first == '$_currentCode'
        ? int.tryParse(stored.last)
        : null;
    if (ms != null) return DateTime.fromMillisecondsSinceEpoch(ms);
    final now = _now();
    await _storage.write(
      _unreadSinceKey,
      '$_currentCode@${now.millisecondsSinceEpoch}',
    );
    return now;
  }

  Future<void> markRead() async {
    _unread = [];
    _notify();
    await _storage.write(_seenCodeKey, '$_currentCode');
    await _storage.delete(_unreadSinceKey);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
