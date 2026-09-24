import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

class DatabaseService {
  static final DatabaseService _instance = DatabaseService._internal();
  factory DatabaseService() => _instance;
  DatabaseService._internal();

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    String path;
    if (kIsWeb) {
      // sqflite has no web plugin; use the WASM/IndexedDB-backed factory.
      databaseFactory = databaseFactoryFfiWeb;
      path = 'shopping_app.db';
    } else {
      final dbPath = await getDatabasesPath();
      path = join(dbPath, 'shopping_app.db');
    }

    return await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE outbox_commands (
            sequence INTEGER PRIMARY KEY AUTOINCREMENT,
            command_id TEXT NOT NULL UNIQUE,
            command BLOB NOT NULL,
            state TEXT NOT NULL CHECK (state IN ('pending', 'in_flight', 'acknowledged', 'rejected')),
            rejection_code TEXT,
            rejection_message TEXT,
            retry_count INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE baskets (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            version INTEGER NOT NULL DEFAULT 0,
            updated_at INTEGER NOT NULL DEFAULT 0,
            deleted_at INTEGER,
            last_synced_cursor INTEGER NOT NULL DEFAULT 0,
            member_count INTEGER NOT NULL DEFAULT 1
          )
        ''');

        await db.execute('''
          CREATE TABLE basket_items (
            basket_id TEXT NOT NULL,
            id TEXT PRIMARY KEY,
            canonical_item_id TEXT NOT NULL,
            name TEXT NOT NULL,
            display_order INTEGER NOT NULL,
            FOREIGN KEY (basket_id) REFERENCES baskets(id) ON DELETE CASCADE
          )
        ''');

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

        await db.execute('''
          CREATE TABLE sync_state (
            key TEXT PRIMARY KEY CHECK (key = 'server_cursor'),
            value INTEGER NOT NULL DEFAULT 0
          )
        ''');

        await db.execute(
          'CREATE INDEX idx_basket_items_basket_id ON basket_items(basket_id)',
        );
        await db.execute(
          'CREATE INDEX idx_outbox_state_sequence ON outbox_commands(state, sequence)',
        );
      },
      // Schema history was folded into version 1: older installs start over and re-pull.
      onDowngrade: onDatabaseDowngradeDelete,
    );
  }

  Future<void> close() async {
    final db = _database;
    if (db != null) {
      await db.close();
      _database = null;
    }
  }

  /// Keeps the outbox.
  Future<void> clearCache() async {
    final db = await database;
    await db.transaction((transaction) async {
      await transaction.delete('basket_items');
      await transaction.delete('baskets');
      await transaction.delete('shops');
      await transaction.delete('sync_state');
    });
  }

  Future<void> clearAll() async {
    final db = await database;
    await db.transaction((transaction) async {
      await transaction.delete('basket_items');
      await transaction.delete('baskets');
      await transaction.delete('shops');
      await transaction.delete('outbox_commands');
      await transaction.delete('sync_state');
    });
  }
}
