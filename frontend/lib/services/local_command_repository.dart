import 'dart:math';

// ignore: depend_on_referenced_packages
import 'package:fixnum/fixnum.dart';
import 'package:sqflite/sqflite.dart';

import '../generated/shopping_sync.pb.dart';
import 'database.dart';

/// Builds and enqueues outbox commands, applying the same optimistic mutation
/// to the replica tables.
///
/// Basket/shop `version` columns double as the client's best-known server
/// version: every mutating command reads the current value as
/// `expected_version`/`expected_basket_version` and then bumps it by one
/// locally, mirroring the server's own increment. This keeps the two in
/// lockstep for the common single-device case and lets the server detect
/// genuine cross-device conflicts (see SyncService's rejection handling).
class LocalCommandRepository {
  LocalCommandRepository({DatabaseService? database})
    : _database = database ?? DatabaseService();

  final DatabaseService _database;

  Future<String> createBasket(String name, {required String deviceId}) async {
    final basketId = _uuid();
    final command = CommandEnvelope(
      commandId: _uuid(),
      deviceId: deviceId,
      clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
      createBasket: CreateBasket(basketId: basketId, name: name.trim()),
    );
    final db = await _database.database;
    await db.transaction((transaction) async {
      await transaction.insert('baskets', {
        'id': basketId,
        'name': name.trim(),
        'version': 1,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
        'last_synced_cursor': 0,
      });
      await _enqueue(transaction, command);
    });
    return basketId;
  }

  Future<String> addBasketItem({
    required String basketId,
    required String name,
    required String deviceId,
  }) async {
    final basketItemId = _uuid();
    final db = await _database.database;
    await db.transaction((transaction) async {
      final expectedVersion = await _bumpBasketVersion(transaction, basketId);
      final command = CommandEnvelope(
        commandId: _uuid(),
        deviceId: deviceId,
        clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
        addBasketItem: AddBasketItem(
          basketId: basketId,
          basketItemId: basketItemId,
          itemName: name.trim(),
          expectedBasketVersion: Int64(expectedVersion),
        ),
      );
      final nextOrder =
          Sqflite.firstIntValue(
            await transaction.rawQuery(
              'SELECT COALESCE(MAX(display_order), -1) + 1 FROM basket_items WHERE basket_id = ?',
              [basketId],
            ),
          ) ??
          0;
      await transaction.insert('basket_items', {
        'id': basketItemId,
        'basket_id': basketId,
        'canonical_item_id': '',
        'name': name.trim(),
        'display_order': nextOrder,
      });
      await _enqueue(transaction, command);
    });
    return basketItemId;
  }

  Future<void> removeBasketItem({
    required String basketId,
    required String basketItemId,
    required String deviceId,
  }) async {
    final db = await _database.database;
    await db.transaction((transaction) async {
      final expectedVersion = await _bumpBasketVersion(transaction, basketId);
      final command = CommandEnvelope(
        commandId: _uuid(),
        deviceId: deviceId,
        clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
        removeBasketItem: RemoveBasketItem(
          basketId: basketId,
          basketItemId: basketItemId,
          expectedBasketVersion: Int64(expectedVersion),
        ),
      );
      await transaction.delete(
        'basket_items',
        where: 'id = ? AND basket_id = ?',
        whereArgs: [basketItemId, basketId],
      );
      await _enqueue(transaction, command);
    });
  }

  Future<void> consumeBasketItem({
    required String basketId,
    required String basketItemId,
    required String shopId,
    required String deviceId,
  }) async {
    final db = await _database.database;
    await db.transaction((transaction) async {
      final expectedVersion = await _bumpBasketVersion(transaction, basketId);
      final command = CommandEnvelope(
        commandId: _uuid(),
        deviceId: deviceId,
        clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
        consumeBasketItem: ConsumeBasketItem(
          basketId: basketId,
          basketItemId: basketItemId,
          shopId: shopId,
          expectedBasketVersion: Int64(expectedVersion),
        ),
      );
      await transaction.delete(
        'basket_items',
        where: 'id = ? AND basket_id = ?',
        whereArgs: [basketItemId, basketId],
      );
      await _enqueue(transaction, command);
    });
  }

  Future<void> deleteBasket({
    required String basketId,
    required String deviceId,
  }) async {
    final db = await _database.database;
    await db.transaction((transaction) async {
      final expectedVersion = await _readBasketVersion(transaction, basketId);
      final command = CommandEnvelope(
        commandId: _uuid(),
        deviceId: deviceId,
        clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
        deleteBasket: DeleteBasket(
          basketId: basketId,
          expectedVersion: Int64(expectedVersion),
        ),
      );
      await transaction.update(
        'baskets',
        {'deleted_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [basketId],
      );
      await _enqueue(transaction, command);
    });
  }

  Future<String> createShop(String name, {required String deviceId}) async {
    final shopId = _uuid();
    final command = CommandEnvelope(
      commandId: _uuid(),
      deviceId: deviceId,
      clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
      createShop: CreateShop(shopId: shopId, name: name.trim()),
    );
    final db = await _database.database;
    await db.transaction((transaction) async {
      await transaction.insert('shops', {
        'id': shopId,
        'name': name.trim(),
        'version': 1,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
        'ordered_item_ids': '[]',
        'last_synced_cursor': 0,
      });
      await _enqueue(transaction, command);
    });
    return shopId;
  }

  Future<void> deleteShop({
    required String shopId,
    required String deviceId,
  }) async {
    final db = await _database.database;
    await db.transaction((transaction) async {
      final expectedVersion = await _readShopVersion(transaction, shopId);
      final command = CommandEnvelope(
        commandId: _uuid(),
        deviceId: deviceId,
        clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
        deleteShop: DeleteShop(
          shopId: shopId,
          expectedVersion: Int64(expectedVersion),
        ),
      );
      await transaction.update(
        'shops',
        {'deleted_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [shopId],
      );
      await _enqueue(transaction, command);
    });
  }

  Future<int> _readBasketVersion(
    Transaction transaction,
    String basketId,
  ) async {
    final rows = await transaction.query(
      'baskets',
      columns: ['version'],
      where: 'id = ?',
      whereArgs: [basketId],
    );
    return rows.isEmpty ? 0 : (rows.first['version'] as int? ?? 0);
  }

  Future<int> _readShopVersion(Transaction transaction, String shopId) async {
    final rows = await transaction.query(
      'shops',
      columns: ['version'],
      where: 'id = ?',
      whereArgs: [shopId],
    );
    return rows.isEmpty ? 0 : (rows.first['version'] as int? ?? 0);
  }

  /// Reads the basket's current (expected) version and optimistically bumps
  /// it by one, matching the increment the server will apply if this command
  /// is accepted.
  Future<int> _bumpBasketVersion(
    Transaction transaction,
    String basketId,
  ) async {
    final expectedVersion = await _readBasketVersion(transaction, basketId);
    await transaction.update(
      'baskets',
      {
        'version': expectedVersion + 1,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [basketId],
    );
    return expectedVersion;
  }

  Future<void> _enqueue(Transaction transaction, CommandEnvelope command) {
    return transaction.insert('outbox_commands', {
      'command_id': command.commandId,
      'command': command.writeToBuffer(),
      'state': 'pending',
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  String _uuid() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}
