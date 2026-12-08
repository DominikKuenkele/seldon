import 'package:web/web.dart' as web;

import 'diagnostics_store.dart';

export 'diagnostics_store_memory.dart' show InMemoryDiagnosticsStore;

DiagnosticsStore platformDiagnosticsStore() => _LocalStorageDiagnosticsStore();

class _LocalStorageDiagnosticsStore implements DiagnosticsStore {
  @override
  String? read(String key) {
    try {
      return web.window.localStorage.getItem(key);
    } catch (_) {
      return null;
    }
  }

  @override
  void write(String key, String value) {
    try {
      web.window.localStorage.setItem(key, value);
    } catch (_) {
      // Diagnostics must never break the app, e.g. with storage blocked or full.
    }
  }
}
