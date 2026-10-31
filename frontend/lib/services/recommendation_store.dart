import 'package:sqflite/sqflite.dart';

import '../models/recommendation.dart';
import 'database.dart';

/// The server's statistics per basket as last fetched, and what this device dismissed.
/// Neither is synced: recommendations are decided on the device.
class RecommendationStore {
  RecommendationStore({DatabaseService? database})
    : _database = database ?? DatabaseService();

  final DatabaseService _database;

  Future<({BasketStats stats, DateTime fetchedAt})?> cached(
    String basketId,
  ) async {
    final db = await _database.database;
    final rows = await db.query(
      'item_stats',
      where: 'basket_id = ?',
      whereArgs: [basketId],
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    return (
      stats: BasketStats.parse(row['payload'] as String),
      fetchedAt: DateTime.fromMillisecondsSinceEpoch(row['fetched_at'] as int),
    );
  }

  Future<void> save(String basketId, String payload) async {
    final db = await _database.database;
    await db.insert('item_stats', {
      'basket_id': basketId,
      'payload': payload,
      'fetched_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Map<String, DateTime>> dismissed(String basketId) async {
    final db = await _database.database;
    final rows = await db.query(
      'dismissed_recommendations',
      where: 'basket_id = ?',
      whereArgs: [basketId],
    );
    return {
      for (final row in rows)
        row['item_id'] as String: DateTime.fromMillisecondsSinceEpoch(
          row['dismissed_at'] as int,
        ),
    };
  }

  // Every purchase holds back too, so old rows are dropped long after any interval.
  static const _kept = Duration(days: 180);

  Future<void> dismiss(String basketId, String itemId) async {
    final db = await _database.database;
    await db.delete(
      'dismissed_recommendations',
      where: 'dismissed_at < ?',
      whereArgs: [DateTime.now().subtract(_kept).millisecondsSinceEpoch],
    );
    await db.insert('dismissed_recommendations', {
      'basket_id': basketId,
      'item_id': itemId,
      'dismissed_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
