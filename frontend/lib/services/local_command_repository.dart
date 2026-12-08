// ignore: depend_on_referenced_packages
import 'package:fixnum/fixnum.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../generated/seldon_sync.pb.dart';
import '../models/item_entry.dart';
import '../models/removed_item.dart';
import '../models/shop_metadata.dart';
import 'database.dart';
import 'diagnostics_log.dart';
import 'removed_items.dart';

const _uuid = Uuid();

Future<String> knownCanonicalItemId(DatabaseExecutor db, String name) async {
  final canonical = ItemEntry.canonical(name);
  final rows = await db.query(
    'basket_items',
    columns: ['name', 'canonical_item_id'],
    where: "canonical_item_id != ''",
  );
  for (final row in rows) {
    if (ItemEntry.canonical(row['name'] as String) == canonical) {
      return row['canonical_item_id'] as String;
    }
  }
  return '';
}

Future<int> nextDisplayOrder(DatabaseExecutor db, String basketId) async =>
    Sqflite.firstIntValue(
      await db.rawQuery(
        'SELECT COALESCE(MAX(display_order), -1) + 1 FROM basket_items WHERE basket_id = ?',
        [basketId],
      ),
    ) ??
    0;

/// False when the entry isn't in the source any more.
Future<bool> moveBasketItemLocally(
  DatabaseExecutor db, {
  required String sourceBasketId,
  required String basketItemId,
  required String targetBasketId,
  required String targetBasketItemId,
}) async {
  final rows = await db.query(
    'basket_items',
    where: 'id = ? AND basket_id = ?',
    whereArgs: [basketItemId, sourceBasketId],
  );
  if (rows.isEmpty) return false;
  final moved = rows.single;
  await db.delete('basket_items', where: 'id = ?', whereArgs: [basketItemId]);
  final name = moved['name'] as String;
  final amount = moved['amount'] as String;
  final canonicalItemId = moved['canonical_item_id'] as String;
  final targetItems = await db.query(
    'basket_items',
    where: 'basket_id = ?',
    whereArgs: [targetBasketId],
  );
  final existing = targetItems
      .where(
        (row) =>
            (canonicalItemId.isNotEmpty &&
                row['canonical_item_id'] == canonicalItemId) ||
            ItemEntry.canonical(row['name'] as String) ==
                ItemEntry.canonical(name),
      )
      .firstOrNull;
  if (existing != null) {
    if (amount.isNotEmpty) {
      await db.update(
        'basket_items',
        {'amount': amount},
        where: 'id = ?',
        whereArgs: [existing['id']],
      );
    }
    return true;
  }
  await db.insert('basket_items', {
    'id': targetBasketItemId,
    'basket_id': targetBasketId,
    'canonical_item_id': canonicalItemId,
    'name': name,
    'amount': amount,
    'display_order': await nextDisplayOrder(db, targetBasketId),
  });
  return true;
}

/// `version` columns mirror the server's: each command sends the current value as its
/// expected version and bumps it locally, as the server will on accept.
class LocalCommandRepository {
  LocalCommandRepository({
    DatabaseService? database,
    DiagnosticsLog? diagnostics,
  }) : _database = database ?? DatabaseService(),
       _diagnostics = diagnostics ?? DiagnosticsLog();

  final DatabaseService _database;
  final DiagnosticsLog _diagnostics;
  Future<void> _diagnosticsDone = Future.value();

  Future<String> createBasket(String name, {required String deviceId}) async {
    final basketId = _uuid.v4();
    final command = CommandEnvelope(
      commandId: _uuid.v4(),
      deviceId: deviceId,
      clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
      createBasket: CreateBasket(basketId: basketId, name: name.trim()),
    );
    final db = await _database.database;
    await _write(db, (transaction) async {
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
    String amount = '',
    String? canonicalItemId,
    required String deviceId,
  }) async {
    final db = await _database.database;
    return _write(
      db,
      (transaction) => _addBasketItem(
        transaction,
        basketId: basketId,
        name: name,
        amount: amount,
        canonicalItemId: canonicalItemId,
        deviceId: deviceId,
      ),
    );
  }

  Future<String> _addBasketItem(
    Transaction transaction, {
    required String basketId,
    required String name,
    required String amount,
    required String? canonicalItemId,
    required String deviceId,
  }) async {
    final basketItemId = _uuid.v4();
    final expectedVersion = await _bumpBasketVersion(transaction, basketId);
    final command = CommandEnvelope(
      commandId: _uuid.v4(),
      deviceId: deviceId,
      clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
      addBasketItem: AddBasketItem(
        basketId: basketId,
        basketItemId: basketItemId,
        itemName: name.trim(),
        amount: amount.trim(),
        expectedBasketVersion: Int64(expectedVersion),
      ),
    );
    await transaction.insert('basket_items', {
      'id': basketItemId,
      'basket_id': basketId,
      'canonical_item_id':
          canonicalItemId ?? await knownCanonicalItemId(transaction, name),
      'name': name.trim(),
      'amount': amount.trim(),
      'display_order': await nextDisplayOrder(transaction, basketId),
    });
    await _enqueue(transaction, command);
    return basketItemId;
  }

  Future<void> setBasketItemAmount({
    required String basketId,
    required String basketItemId,
    required String amount,
    required String deviceId,
  }) async {
    final db = await _database.database;
    await _write(db, (transaction) async {
      final expectedVersion = await _bumpBasketVersion(transaction, basketId);
      final command = CommandEnvelope(
        commandId: _uuid.v4(),
        deviceId: deviceId,
        clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
        setBasketItemAmount: SetBasketItemAmount(
          basketId: basketId,
          basketItemId: basketItemId,
          amount: amount.trim(),
          expectedBasketVersion: Int64(expectedVersion),
        ),
      );
      await transaction.update(
        'basket_items',
        {'amount': amount.trim()},
        where: 'id = ? AND basket_id = ?',
        whereArgs: [basketItemId, basketId],
      );
      await _enqueue(transaction, command);
    });
  }

  Future<void> removeBasketItem({
    required String basketId,
    required String basketItemId,
    required String deviceId,
  }) => removeBasketItems(
    basketId: basketId,
    basketItemIds: [basketItemId],
    deviceId: deviceId,
  );

  Future<void> removeBasketItems({
    required String basketId,
    required Iterable<String> basketItemIds,
    required String deviceId,
  }) async {
    final db = await _database.database;
    await _write(db, (transaction) async {
      for (final basketItemId in basketItemIds) {
        final present = await transaction.query(
          'basket_items',
          columns: ['id'],
          where: 'id = ? AND basket_id = ?',
          whereArgs: [basketItemId, basketId],
        );
        if (present.isEmpty) continue;
        final expectedVersion = await _bumpBasketVersion(transaction, basketId);
        final command = CommandEnvelope(
          commandId: _uuid.v4(),
          deviceId: deviceId,
          clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
          removeBasketItem: RemoveBasketItem(
            basketId: basketId,
            basketItemId: basketItemId,
            expectedBasketVersion: Int64(expectedVersion),
          ),
        );
        await _removeLocally(
          transaction,
          basketId,
          basketItemId,
          RemovalReason.deleted,
        );
        await _enqueue(transaction, command);
      }
    });
  }

  Future<void> moveBasketItems({
    required String sourceBasketId,
    required Iterable<String> basketItemIds,
    required String targetBasketId,
    required String deviceId,
  }) async {
    final db = await _database.database;
    await _write(db, (transaction) async {
      for (final basketItemId in basketItemIds) {
        final targetBasketItemId = _uuid.v4();
        final moved = await moveBasketItemLocally(
          transaction,
          sourceBasketId: sourceBasketId,
          basketItemId: basketItemId,
          targetBasketId: targetBasketId,
          targetBasketItemId: targetBasketItemId,
        );
        if (!moved) continue;
        final expectedSourceVersion = await _bumpBasketVersion(
          transaction,
          sourceBasketId,
        );
        final expectedTargetVersion = await _bumpBasketVersion(
          transaction,
          targetBasketId,
        );
        await _enqueue(
          transaction,
          CommandEnvelope(
            commandId: _uuid.v4(),
            deviceId: deviceId,
            clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
            moveBasketItem: MoveBasketItem(
              sourceBasketId: sourceBasketId,
              basketItemId: basketItemId,
              expectedSourceVersion: Int64(expectedSourceVersion),
              targetBasketId: targetBasketId,
              targetBasketItemId: targetBasketItemId,
              expectedTargetVersion: Int64(expectedTargetVersion),
            ),
          ),
        );
      }
    });
  }

  Future<void> consumeBasketItem({
    required String basketId,
    required String basketItemId,
    required String shopId,
    required String deviceId,
  }) async {
    final db = await _database.database;
    await _write(
      db,
      (transaction) => _consumeBasketItem(
        transaction,
        basketId: basketId,
        basketItemId: basketItemId,
        shopId: shopId,
        deviceId: deviceId,
      ),
    );
  }

  Future<void> buyBasketItem({
    required String basketId,
    required String name,
    required String canonicalItemId,
    required String shopId,
    required String deviceId,
  }) async {
    final db = await _database.database;
    await _write(db, (transaction) async {
      final basketItemId = await _addBasketItem(
        transaction,
        basketId: basketId,
        name: name,
        amount: '',
        canonicalItemId: canonicalItemId,
        deviceId: deviceId,
      );
      await _consumeBasketItem(
        transaction,
        basketId: basketId,
        basketItemId: basketItemId,
        shopId: shopId,
        deviceId: deviceId,
      );
    });
  }

  Future<void> _consumeBasketItem(
    Transaction transaction, {
    required String basketId,
    required String basketItemId,
    required String shopId,
    required String deviceId,
  }) async {
    final expectedVersion = await _bumpBasketVersion(transaction, basketId);
    final command = CommandEnvelope(
      commandId: _uuid.v4(),
      deviceId: deviceId,
      clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
      consumeBasketItem: ConsumeBasketItem(
        basketId: basketId,
        basketItemId: basketItemId,
        shopId: shopId,
        expectedBasketVersion: Int64(expectedVersion),
      ),
    );
    await _removeLocally(
      transaction,
      basketId,
      basketItemId,
      RemovalReason.consumed,
    );
    await _enqueue(transaction, command);
  }

  Future<void> deleteBasket({
    required String basketId,
    required String deviceId,
  }) async {
    final db = await _database.database;
    await _write(db, (transaction) async {
      final expectedVersion = await _readBasketVersion(transaction, basketId);
      final command = CommandEnvelope(
        commandId: _uuid.v4(),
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

  Future<void> renameBasket({
    required String basketId,
    required String name,
    required String deviceId,
  }) async {
    final db = await _database.database;
    await _write(db, (transaction) async {
      final expectedVersion = await _bumpBasketVersion(transaction, basketId);
      final command = CommandEnvelope(
        commandId: _uuid.v4(),
        deviceId: deviceId,
        clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
        renameBasket: RenameBasket(
          basketId: basketId,
          name: name.trim(),
          expectedVersion: Int64(expectedVersion),
        ),
      );
      await transaction.update(
        'baskets',
        {'name': name.trim()},
        where: 'id = ?',
        whereArgs: [basketId],
      );
      await _enqueue(transaction, command);
    });
  }

  Future<String> createShop(String name, {required String deviceId}) async {
    final shopId = _uuid.v4();
    final command = CommandEnvelope(
      commandId: _uuid.v4(),
      deviceId: deviceId,
      clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
      createShop: CreateShop(shopId: shopId, name: name.trim()),
    );
    final db = await _database.database;
    await _write(db, (transaction) async {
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
    await _write(db, (transaction) async {
      final expectedVersion = await _readShopVersion(transaction, shopId);
      final command = CommandEnvelope(
        commandId: _uuid.v4(),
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

  Future<void> renameShop({
    required String shopId,
    required String name,
    required String deviceId,
  }) async {
    final db = await _database.database;
    await _write(db, (transaction) async {
      final expectedVersion = await _readShopVersion(transaction, shopId);
      final command = CommandEnvelope(
        commandId: _uuid.v4(),
        deviceId: deviceId,
        clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
        renameShop: RenameShop(
          shopId: shopId,
          name: name.trim(),
          expectedVersion: Int64(expectedVersion),
        ),
      );
      await transaction.update(
        'shops',
        {
          'name': name.trim(),
          'version': expectedVersion + 1,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'id = ?',
        whereArgs: [shopId],
      );
      await _enqueue(transaction, command);
    });
  }

  Future<void> setShopLocation({
    required String shopId,
    required GeoPoint? location,
    required String deviceId,
  }) async {
    final db = await _database.database;
    await _write(db, (transaction) async {
      final expectedVersion = await _readShopVersion(transaction, shopId);
      final command = CommandEnvelope(
        commandId: _uuid.v4(),
        deviceId: deviceId,
        clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
        setShopLocation: SetShopLocation(
          shopId: shopId,
          location: location == null
              ? null
              : ShopLocation(
                  latitude: location.latitude,
                  longitude: location.longitude,
                ),
          expectedVersion: Int64(expectedVersion),
        ),
      );
      await transaction.update(
        'shops',
        {
          'latitude': location?.latitude,
          'longitude': location?.longitude,
          'version': expectedVersion + 1,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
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

  Future<void> _removeLocally(
    Transaction transaction,
    String basketId,
    String basketItemId,
    RemovalReason reason,
  ) async {
    final rows = await transaction.query(
      'basket_items',
      where: 'id = ? AND basket_id = ?',
      whereArgs: [basketItemId, basketId],
    );
    if (rows.isEmpty) return;
    await transaction.delete(
      'basket_items',
      where: 'id = ? AND basket_id = ?',
      whereArgs: [basketItemId, basketId],
    );
    await recordRemoval(transaction, rows.first, reason);
  }

  Future<void> restoreRemovedItem(
    RemovedItem removed, {
    required String deviceId,
  }) async {
    final db = await _database.database;
    // Gone already when a second tap comes in: it must not add the item again.
    await _write(db, (transaction) async {
      final taken = await transaction.delete(
        'removed_items',
        where: 'id = ?',
        whereArgs: [removed.id],
      );
      if (taken == 0) return;
      await _addBasketItem(
        transaction,
        basketId: removed.basketId,
        name: removed.name,
        amount: removed.amount,
        canonicalItemId: removed.canonicalItemId.isEmpty
            ? null
            : removed.canonicalItemId,
        deviceId: deviceId,
      );
    });
  }

  Future<T> _write<T>(
    Database db,
    Future<T> Function(Transaction transaction) action,
  ) async {
    final result = await db.transaction(action);
    _diagnosticsDone = _diagnosticsDone.then((_) => _recordQueued(db));
    await _diagnosticsDone;
    return result;
  }

  Future<void> _recordQueued(Database db) async {
    try {
      final rows = await db.query(
        'outbox_commands',
        columns: ['sequence', 'command'],
        where: 'sequence > ?',
        whereArgs: [_diagnostics.recordedOutboxSequence ?? 0],
        orderBy: 'sequence',
      );
      for (final row in rows) {
        final command = CommandEnvelope.fromBuffer(row['command'] as List<int>);
        _diagnostics.recordQueued(
          row['sequence'] as int,
          '${command.whichCommand().name} ${command.commandId.substring(0, 8)}',
        );
      }
    } catch (_) {
      // The write has committed; reporting it as failed would invite a duplicate.
    }
  }

  Future<void> _enqueue(Transaction transaction, CommandEnvelope command) {
    return transaction.insert('outbox_commands', {
      'command_id': command.commandId,
      'command': command.writeToBuffer(),
      'state': 'pending',
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }
}
