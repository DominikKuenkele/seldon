import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/removed_item.dart';

const removedItemsKept = 10;
const removedItemsWindow = Duration(minutes: 30);

const _uuid = Uuid();

Future<void> recordRemoval(
  DatabaseExecutor db,
  Map<String, Object?> basketItem,
  RemovalReason reason, {
  DateTime? removedAt,
}) async {
  final basketId = basketItem['basket_id'] as String;
  await db.insert('removed_items', {
    'id': _uuid.v4(),
    'basket_id': basketId,
    'name': basketItem['name'],
    'amount': basketItem['amount'] ?? '',
    'canonical_item_id': basketItem['canonical_item_id'] ?? '',
    'reason': reason.name,
    'removed_at': (removedAt ?? DateTime.now()).millisecondsSinceEpoch,
  });
  await _prune(db, basketId);
}

Future<List<RemovedItem>> recentlyRemoved(
  DatabaseExecutor db,
  String basketId, {
  DateTime? now,
}) async {
  final since = (now ?? DateTime.now()).subtract(removedItemsWindow);
  final rows = await db.query(
    'removed_items',
    where: 'basket_id = ? AND removed_at > ?',
    whereArgs: [basketId, since.millisecondsSinceEpoch],
    orderBy: 'removed_at DESC',
    limit: removedItemsKept,
  );
  return [
    for (final row in rows)
      RemovedItem(
        id: row['id'] as String,
        basketId: row['basket_id'] as String,
        name: row['name'] as String,
        amount: row['amount'] as String,
        canonicalItemId: row['canonical_item_id'] as String,
        reason: RemovalReason.values.byName(row['reason'] as String),
        removedAt: DateTime.fromMillisecondsSinceEpoch(
          row['removed_at'] as int,
        ),
      ),
  ];
}

Future<void> _prune(DatabaseExecutor db, String basketId) async {
  final since = DateTime.now().subtract(removedItemsWindow);
  await db.delete(
    'removed_items',
    where: 'removed_at <= ?',
    whereArgs: [since.millisecondsSinceEpoch],
  );
  await db.rawDelete(
    'DELETE FROM removed_items WHERE basket_id = ? AND id NOT IN '
    '(SELECT id FROM removed_items WHERE basket_id = ? '
    'ORDER BY removed_at DESC LIMIT ?)',
    [basketId, basketId, removedItemsKept],
  );
}
