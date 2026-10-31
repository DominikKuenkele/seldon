import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class KeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
  Future<void> delete(String key);
}

class SecureKeyValueStore implements KeyValueStore {
  const SecureKeyValueStore([
    this._storage = const FlutterSecureStorage(aOptions: AndroidOptions()),
  ]);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String? value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class InMemoryKeyValueStore implements KeyValueStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
  }

  @override
  Future<void> delete(String key) async => _values.remove(key);
}

class OnceFlag {
  final String key;
  final KeyValueStore _storage;
  bool isSet = false;

  OnceFlag(this.key, {this._storage = const SecureKeyValueStore()});

  Future<void> load() async => isSet = await _storage.read(key) == 'true';

  Future<void> set() async {
    isSet = true;
    await _storage.write(key, 'true');
  }

  Future<void> clear() async {
    isSet = false;
    await _storage.delete(key);
  }
}
