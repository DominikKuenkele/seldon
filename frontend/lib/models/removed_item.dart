enum RemovalReason { consumed, deleted, elsewhere }

class RemovedItem {
  final String id;
  final String basketId;
  final String name;
  final String amount;
  final String canonicalItemId;
  final RemovalReason reason;
  final DateTime removedAt;

  RemovedItem({
    required this.id,
    required this.basketId,
    required this.name,
    required this.amount,
    required this.canonicalItemId,
    required this.reason,
    required this.removedAt,
  });
}
