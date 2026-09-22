class BasketItem {
  final String itemId;
  final String name;

  BasketItem({required this.itemId, required this.name});

  factory BasketItem.fromJson(Map<String, dynamic> json) {
    return BasketItem(
      itemId: json['item_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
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
