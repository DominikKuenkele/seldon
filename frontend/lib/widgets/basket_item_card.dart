import 'package:flutter/material.dart';

import '../models/basket.dart';

class BasketItemCard extends StatelessWidget {
  final BasketItem item;
  final bool isConsumed;
  final VoidCallback onConsume;
  final VoidCallback onDelete;
  final VoidCallback onDismissed;

  const BasketItemCard({
    super.key,
    required this.item,
    required this.isConsumed,
    required this.onConsume,
    required this.onDelete,
    required this.onDismissed,
  });

  @override
  Widget build(BuildContext context) {
    return Dismissible(
      key: Key(item.itemId),
      direction: DismissDirection.startToEnd,
      background: Container(
        color: Colors.red,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        child: const Icon(Icons.delete, color: Colors.white, size: 32),
      ),
      onDismissed: (direction) => onDismissed(),
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        child: ListTile(
          leading: Checkbox(
            value: isConsumed,
            onChanged: (bool? value) => onConsume(),
          ),
          title: Text(
            item.name,
            style: TextStyle(
              decoration: isConsumed ? TextDecoration.lineThrough : null,
              color: isConsumed ? Colors.grey : null,
            ),
          ),
          trailing: IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: onDelete,
            tooltip: 'Delete',
          ),
        ),
      ),
    );
  }
}
