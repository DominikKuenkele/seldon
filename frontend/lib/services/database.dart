import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

class DatabaseService {
  static final DatabaseService _instance = DatabaseService._internal();
  factory DatabaseService() => _instance;
  DatabaseService._internal() : _factory = null, _path = null;

  /// A separate database, e.g. one per simulated device in tests.
  DatabaseService.using(DatabaseFactory factory, String path)
    : _factory = factory,
      _path = path;

  final DatabaseFactory? _factory;
  final String? _path;

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final factory = _factory;
    if (factory != null) {
      return factory.openDatabase(
        _path!,
        options: OpenDatabaseOptions(
          version: _schemaVersion,
          onCreate: _createSchema,
          onUpgrade: _upgradeSchema,
          singleInstance: false,
        ),
      );
    }

    String path;
    if (kIsWeb) {
      // sqflite has no web plugin; use the WASM/IndexedDB-backed factory.
      databaseFactory = databaseFactoryFfiWeb;
      path = 'seldon.db';
    } else {
      final dbPath = await getDatabasesPath();
      path = join(dbPath, 'seldon.db');
    }

    return await openDatabase(
      path,
      version: _schemaVersion,
      onCreate: _createSchema,
      onUpgrade: _upgradeSchema,
      onDowngrade: onDatabaseDowngradeDelete,
    );
  }

  static const _schemaVersion = 5;

  static Future<void> _upgradeSchema(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await db.execute(
        "ALTER TABLE basket_items ADD COLUMN amount TEXT NOT NULL DEFAULT ''",
      );
    }
    if (oldVersion < 3) {
      await db.execute('ALTER TABLE shops ADD COLUMN latitude REAL');
      await db.execute('ALTER TABLE shops ADD COLUMN longitude REAL');
      // Locations this app already pulled were dropped before it knew them; the
      // log replayed from the start brings them back.
      await db.update('sync_state', {'value': 0});
    }
    if (oldVersion < 4) await _createRemovedItems(db);
    if (oldVersion < 5) await _createRecommendationTables(db);
  }

  // The server's purchase statistics per basket, cached for offline use, and what this
  // device dismissed.
  static Future<void> _createRecommendationTables(Database db) async {
    await db.execute('''
      CREATE TABLE item_stats (
        basket_id TEXT PRIMARY KEY,
        payload TEXT NOT NULL,
        fetched_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE dismissed_recommendations (
        basket_id TEXT NOT NULL,
        item_id TEXT NOT NULL,
        dismissed_at INTEGER NOT NULL,
        PRIMARY KEY (basket_id, item_id)
      )
    ''');
  }

  static Future<void> _createRemovedItems(Database db) async {
    await db.execute('''
      CREATE TABLE removed_items (
        id TEXT PRIMARY KEY,
        basket_id TEXT NOT NULL,
        name TEXT NOT NULL,
        amount TEXT NOT NULL DEFAULT '',
        canonical_item_id TEXT NOT NULL DEFAULT '',
        reason TEXT NOT NULL CHECK (reason IN ('consumed', 'deleted', 'elsewhere')),
        removed_at INTEGER NOT NULL
      )
    ''');
  }

  static Future<void> _createSchema(Database db, int version) async {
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
        amount TEXT NOT NULL DEFAULT '',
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
        member_count INTEGER NOT NULL DEFAULT 1,
        latitude REAL,
        longitude REAL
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
    await _createRemovedItems(db);
    await _createRecommendationTables(db);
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
      await transaction.delete('removed_items');
      await transaction.delete('item_stats');
      await transaction.delete('dismissed_recommendations');
      await transaction.delete('baskets');
      await transaction.delete('shops');
      await transaction.delete('sync_state');
    });
  }

  Future<void> clearAll() async {
    final db = await database;
    await db.transaction((transaction) async {
      await transaction.delete('basket_items');
      await transaction.delete('removed_items');
      await transaction.delete('item_stats');
      await transaction.delete('dismissed_recommendations');
      await transaction.delete('baskets');
      await transaction.delete('shops');
      await transaction.delete('outbox_commands');
      await transaction.delete('sync_state');
    });
  }

  /// Keeps the outbox: a guest's queued changes still belong to the account
  /// the guest merged into, but the replica and cursor were the guest's.
  Future<void> resetReplica() async {
    final db = await database;
    await db.transaction((transaction) async {
      await transaction.delete('basket_items');
      await transaction.delete('removed_items');
      await transaction.delete('item_stats');
      await transaction.delete('dismissed_recommendations');
      await transaction.delete('baskets');
      await transaction.delete('shops');
      await transaction.delete('sync_state');
    });
  }
}
