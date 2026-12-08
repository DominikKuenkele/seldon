export 'diagnostics_store_memory.dart'
    if (dart.library.js_interop) 'diagnostics_store_web.dart';

abstract interface class DiagnosticsStore {
  String? read(String key);
  void write(String key, String value);
}
