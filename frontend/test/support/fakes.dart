import 'dart:async';

import 'package:shopping/services/connectivity_service.dart';
import 'package:shopping/services/database.dart';
import 'package:shopping/services/key_value_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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

class FakeOnlineStatus implements OnlineStatus {
  FakeOnlineStatus({this.isOnline = true});

  @override
  bool isOnline;

  @override
  Stream<bool> get onlineStatusStream => const Stream.empty();

  @override
  Future<void> initialize() async {}
}

/// A fresh, private in-memory database, like one device's local storage.
DatabaseService newInMemoryDatabase() {
  sqfliteFfiInit();
  return DatabaseService.using(databaseFactoryFfi, inMemoryDatabasePath);
}
