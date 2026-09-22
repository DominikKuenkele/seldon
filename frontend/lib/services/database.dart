import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

/// Central database service managing both cache and operations queue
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
      // No native filesystem to resolve a path against, and no plugin
      // registered for the default sqflite factory on web — swap in the
      // WASM/IndexedDB-backed factory before opening anything.
      databaseFactory = databaseFactoryFfiWeb;
      path = 'shopping_app.db';
    } else {
      final dbPath = await getDatabasesPath();
      path = join(dbPath, 'shopping_app.db');
    }

    return await openDatabase(
      path,
      version: 4,
      onCreate: (db, version) async {
        // Durable command outbox. Commands are protobuf bytes, ordered locally.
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

        // Baskets cache table
        await db.execute('''
          CREATE TABLE baskets (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            version INTEGER NOT NULL DEFAULT 0,
            updated_at INTEGER NOT NULL DEFAULT 0,
            deleted_at INTEGER,
            last_synced_cursor INTEGER NOT NULL DEFAULT 0
          )
        ''');

        // Basket items cache table with item_id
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

        // Shops cache table (metadata only - no layout/order data)
        await db.execute('''
          CREATE TABLE shops (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            version INTEGER NOT NULL DEFAULT 0,
            updated_at INTEGER NOT NULL DEFAULT 0,
            deleted_at INTEGER,
            ordered_item_ids TEXT NOT NULL DEFAULT '[]',
            last_synced_cursor INTEGER NOT NULL DEFAULT 0
          )
        ''');

        // A single server-issued cursor is advanced atomically with replica changes.
        await db.execute('''
          CREATE TABLE sync_state (
            key TEXT PRIMARY KEY CHECK (key = 'server_cursor'),
            value INTEGER NOT NULL DEFAULT 0
          )
        ''');

        // Indexes for performance
        await db.execute(
          'CREATE INDEX idx_basket_items_basket_id ON basket_items(basket_id)',
        );
        await db.execute(
          'CREATE INDEX idx_outbox_state_sequence ON outbox_commands(state, sequence)',
        );
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          debugPrint(
            '[DatabaseService] Migrating to version 2: recreating basket_items',
          );
          await db.execute('DROP TABLE IF EXISTS basket_items');
          await db.execute('''
            CREATE TABLE basket_items (
              basket_id TEXT NOT NULL,
              item_id TEXT NOT NULL,
              item_name TEXT NOT NULL,
              last_modified INTEGER NOT NULL,
              display_order INTEGER NOT NULL,
              PRIMARY KEY (basket_id, item_id),
              FOREIGN KEY (basket_id) REFERENCES baskets(id) ON DELETE CASCADE
            )
          ''');
          await db.execute(
            'CREATE INDEX idx_basket_items_basket_id ON basket_items(basket_id)',
          );
        }
        if (oldVersion < 3) {
          debugPrint(
            '[DatabaseService] Migrating to version 3: adding sync metadata columns',
          );
          await db.execute(
            'ALTER TABLE operations ADD COLUMN client_id TEXT NOT NULL DEFAULT \'\'',
          );
          await db.execute(
            'ALTER TABLE baskets ADD COLUMN version INTEGER NOT NULL DEFAULT 0',
          );
          await db.execute(
            'ALTER TABLE baskets ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0',
          );
          await db.execute('ALTER TABLE baskets ADD COLUMN deleted_at INTEGER');
          await db.execute(
            'ALTER TABLE shops ADD COLUMN version INTEGER NOT NULL DEFAULT 0',
          );
          await db.execute(
            'ALTER TABLE shops ADD COLUMN updated_at INTEGER NOT NULL DEFAULT 0',
          );
          await db.execute('ALTER TABLE shops ADD COLUMN deleted_at INTEGER');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS sync_cursor (
              key TEXT PRIMARY KEY,
              value INTEGER NOT NULL
            )
          ''');
        }
        if (oldVersion < 4) {
          await db.execute('DROP TABLE IF EXISTS operations');
          await db.execute('DROP TABLE IF EXISTS sync_cursor');
          await db.execute('DROP TABLE IF EXISTS basket_items');
          await db.execute('DROP TABLE IF EXISTS baskets');
          await db.execute('DROP TABLE IF EXISTS shops');
          await db.execute('DROP TABLE IF EXISTS outbox_commands');
          await db.execute('DROP TABLE IF EXISTS sync_state');
          await db.execute(
            '''CREATE TABLE outbox_commands (sequence INTEGER PRIMARY KEY AUTOINCREMENT, command_id TEXT NOT NULL UNIQUE, command BLOB NOT NULL, state TEXT NOT NULL CHECK (state IN ('pending', 'in_flight', 'acknowledged', 'rejected')), rejection_code TEXT, rejection_message TEXT, retry_count INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL)''',
          );
          await db.execute(
            '''CREATE TABLE baskets (id TEXT PRIMARY KEY, name TEXT NOT NULL, version INTEGER NOT NULL DEFAULT 0, updated_at INTEGER NOT NULL DEFAULT 0, deleted_at INTEGER, last_synced_cursor INTEGER NOT NULL DEFAULT 0)''',
          );
          await db.execute(
            '''CREATE TABLE basket_items (id TEXT PRIMARY KEY, basket_id TEXT NOT NULL, canonical_item_id TEXT NOT NULL, name TEXT NOT NULL, display_order INTEGER NOT NULL, FOREIGN KEY (basket_id) REFERENCES baskets(id) ON DELETE CASCADE)''',
          );
          await db.execute(
            '''CREATE TABLE shops (id TEXT PRIMARY KEY, name TEXT NOT NULL, version INTEGER NOT NULL DEFAULT 0, updated_at INTEGER NOT NULL DEFAULT 0, deleted_at INTEGER, ordered_item_ids TEXT NOT NULL DEFAULT '[]', last_synced_cursor INTEGER NOT NULL DEFAULT 0)''',
          );
          await db.execute(
            "CREATE TABLE sync_state (key TEXT PRIMARY KEY CHECK (key = 'server_cursor'), value INTEGER NOT NULL DEFAULT 0)",
          );
          await db.execute(
            'CREATE INDEX idx_outbox_state_sequence ON outbox_commands(state, sequence)',
          );
        }
      },
    );
  }

  Future<void> close() async {
    final db = _database;
    if (db != null) {
      await db.close();
      _database = null;
    }
  }

  /// Clear all cache data (operations queue is NOT cleared)
  Future<void> clearCache() async {
    final db = await database;
    await db.transaction((transaction) async {
      await transaction.delete('basket_items');
      await transaction.delete('baskets');
      await transaction.delete('shops');
      await transaction.delete('sync_state');
    });
  }

  /// Clear everything including operations queue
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
