import 'diagnostics_store.dart';

DiagnosticsStore platformDiagnosticsStore() => InMemoryDiagnosticsStore();

class InMemoryDiagnosticsStore implements DiagnosticsStore {
  final Map<String, String> _values = {};

  @override
  String? read(String key) => _values[key];

  @override
  void write(String key, String value) => _values[key] = value;
}
