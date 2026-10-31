import 'dart:convert';

import '../models/basket.dart';
import '../models/basket_metadata.dart';
import '../models/removed_item.dart';
import '../models/shop_metadata.dart';
import 'database.dart';
import 'removed_items.dart' as removed_items;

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
            memberCount: row['member_count'] as int? ?? 1,
          ),
        )
        .toList();
  }

  Future<Basket?> getBasket(String basketId, {String? shopId}) async {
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

    var items = itemRows
        .map(
          (row) => BasketItem(
            itemId: row['id'] as String,
            name: row['name'] as String,
            amount: row['amount'] as String? ?? '',
            canonicalItemId: row['canonical_item_id'] as String? ?? '',
          ),
        )
        .toList();

    if (shopId != null && shopId.isNotEmpty) {
      items = applyShopOrder(items, await shopItemOrder(shopId));
    }

    return Basket(
      id: basketId,
      name: basketRows.first['name'] as String,
      items: items,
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
            memberCount: row['member_count'] as int? ?? 1,
            location: _locationOf(row),
          ),
        )
        .toList();
  }

  static GeoPoint? _locationOf(Map<String, Object?> row) {
    final latitude = row['latitude'] as double?;
    final longitude = row['longitude'] as double?;
    if (latitude == null || longitude == null) return null;
    return GeoPoint(latitude, longitude);
  }

  Future<List<RemovedItem>> recentlyRemoved(String basketId) async =>
      removed_items.recentlyRemoved(await _database.database, basketId);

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

/// Items not in the order go last, in their original order: partitioned rather
/// than sorted, since List.sort isn't stable.
List<BasketItem> applyShopOrder(
  List<BasketItem> items,
  List<String> orderedCanonicalItemIds,
) {
  if (orderedCanonicalItemIds.isEmpty) return items;

  final position = <String, int>{
    for (var i = 0; i < orderedCanonicalItemIds.length; i++)
      orderedCanonicalItemIds[i]: i,
  };

  final ordered = <BasketItem>[];
  final unordered = <BasketItem>[];
  for (final item in items) {
    (position.containsKey(item.canonicalItemId) ? ordered : unordered).add(
      item,
    );
  }
  ordered.sort(
    (a, b) =>
        position[a.canonicalItemId]!.compareTo(position[b.canonicalItemId]!),
  );

  return [...ordered, ...unordered];
}

int countInShopOrder(
  List<BasketItem> items,
  List<String> orderedCanonicalItemIds,
) {
  final ordered = orderedCanonicalItemIds.toSet();
  return items.where((item) => ordered.contains(item.canonicalItemId)).length;
}
