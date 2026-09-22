import 'dart:convert';

import '../models/basket.dart';
import '../models/basket_metadata.dart';
import '../models/shop_metadata.dart';
import 'database.dart';

/// Reads local state directly from the SQLite replica.
///
/// The replica is updated transactionally alongside outbox commands and
/// authoritative sync-change application, so reads here never need to replay
/// pending operations on top of a stale cache.
class ReplicaRepository {
  ReplicaRepository({DatabaseService? database})
    : _database = database ?? DatabaseService();

  final DatabaseService _database;

  Future<List<BasketMetadata>> listBaskets() async {
    final db = await _database.database;
    final rows = await db.query(
      'baskets',
      where: 'deleted_at IS NULL',
      orderBy: 'updated_at DESC',
    );
    return rows
        .map(
          (row) => BasketMetadata(
            id: row['id'] as String,
            name: row['name'] as String,
            version: row['version'] as int? ?? 0,
            updatedAt: row['updated_at'] as int? ?? 0,
            deletedAt: row['deleted_at'] as int?,
          ),
        )
        .toList();
  }

  Future<Basket?> getBasket(String basketId) async {
    final db = await _database.database;
    final basketRows = await db.query(
      'baskets',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [basketId],
    );
    if (basketRows.isEmpty) return null;

    final itemRows = await db.query(
      'basket_items',
      where: 'basket_id = ?',
      whereArgs: [basketId],
      orderBy: 'display_order ASC',
    );

    return Basket(
      id: basketId,
      name: basketRows.first['name'] as String,
      items: itemRows
          .map(
            (row) => BasketItem(
              itemId: row['id'] as String,
              name: row['name'] as String,
            ),
          )
          .toList(),
    );
  }

  Future<List<ShopMetadata>> listShops() async {
    final db = await _database.database;
    final rows = await db.query(
      'shops',
      where: 'deleted_at IS NULL',
      orderBy: 'updated_at DESC',
    );
    return rows
        .map(
          (row) => ShopMetadata(
            id: row['id'] as String,
            name: row['name'] as String,
            version: row['version'] as int? ?? 0,
            updatedAt: row['updated_at'] as int? ?? 0,
            deletedAt: row['deleted_at'] as int?,
          ),
        )
        .toList();
  }

  /// Ordered canonical item ids for a shop, as last received from the server.
  Future<List<String>> shopItemOrder(String shopId) async {
    final db = await _database.database;
    final rows = await db.query(
      'shops',
      columns: ['ordered_item_ids'],
      where: 'id = ?',
      whereArgs: [shopId],
    );
    if (rows.isEmpty) return [];
    final raw = rows.first['ordered_item_ids'] as String? ?? '[]';
    return (jsonDecode(raw) as List<dynamic>).cast<String>();
  }
}
