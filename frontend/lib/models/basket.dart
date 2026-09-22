class BasketItem {
  final String itemId;
  final String name;
  final String canonicalItemId;

  BasketItem({
    required this.itemId,
    required this.name,
    required this.canonicalItemId,
  });

  factory BasketItem.fromJson(Map<String, dynamic> json) {
    return BasketItem(
      itemId: json['item_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      canonicalItemId: json['canonical_item_id']?.toString() ?? '',
    );
  }
}

class Basket {
  final String id;
  final String name;
  final List<BasketItem> items;

  Basket({required this.id, required this.name, required this.items});

  factory Basket.fromJson(Map<String, dynamic> json) {
    return Basket(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      items:
          (json['items'] as List<dynamic>?)
              ?.map((item) => BasketItem.fromJson(item as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}
