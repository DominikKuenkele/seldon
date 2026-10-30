import 'item_entry.dart';

class Item {
  final String id;
  final String name;

  Item({required this.id, required this.name});

  factory Item.fromJson(Map<String, dynamic> json) {
    return Item(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {'id': id, 'name': name};
  }
}

Item? suggestionNamed(List<Item> suggestions, String name) {
  final canonical = ItemEntry.canonical(name);
  for (final suggestion in suggestions) {
    if (ItemEntry.canonical(suggestion.name) == canonical) return suggestion;
  }
  return null;
}
