import 'dart:async';

import 'package:seldon/services/connectivity_service.dart';
import 'package:seldon/services/database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

export 'package:seldon/services/key_value_store.dart'
    show InMemoryKeyValueStore;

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
