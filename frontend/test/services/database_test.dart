import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:seldon/services/database.dart';
import 'package:seldon/services/replica_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test('a version 2 database gains shop locations, keeps its shops and pulls '
      'everything again', () async {
    sqfliteFfiInit();
    final directory = await Directory.systemTemp.createTemp('seldon-db');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/seldon.db';
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE shops (
              id TEXT PRIMARY KEY,
              name TEXT NOT NULL,
              version INTEGER NOT NULL DEFAULT 0,
              updated_at INTEGER NOT NULL DEFAULT 0,
              deleted_at INTEGER,
              ordered_item_ids TEXT NOT NULL DEFAULT '[]',
              last_synced_cursor INTEGER NOT NULL DEFAULT 0,
              member_count INTEGER NOT NULL DEFAULT 1
            )
          ''');
          await db.insert('shops', {'id': 'market', 'name': 'Market'});
          await db.execute('''
            CREATE TABLE sync_state (
              key TEXT PRIMARY KEY CHECK (key = 'server_cursor'),
              value INTEGER NOT NULL DEFAULT 0
            )
          ''');
          await db.insert('sync_state', {'key': 'server_cursor', 'value': 42});
        },
      ),
    );
    await old.close();

    final database = DatabaseService.using(databaseFactoryFfi, path);
    addTearDown(() async => (await database.database).close());
    final shops = await ReplicaRepository(database: database).listShops();

    expect(shops.single.name, 'Market');
    expect(shops.single.location, isNull);
    final db = await database.database;
    expect((await db.query('sync_state')).single['value'], 0);
    await db.update('shops', {'latitude': 1.5, 'longitude': 2.5});
    expect(
      (await ReplicaRepository(database: database).listShops()).single.location,
      isNotNull,
    );
  });
}
