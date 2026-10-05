import 'package:flutter_test/flutter_test.dart';
import 'package:seldon/models/item_entry.dart';

void main() {
  test('the amount is what follows the first # up to the next space', () {
    final cases = {
      'oat milk #2': ('oat milk', '2'),
      'flour #500g': ('flour', '500g'),
      '#2 cups flour': ('cups flour', '2'),
      'oat #2 milk': ('oat milk', '2'),
      '  oat   milk  ': ('oat milk', ''),
      'milk #': ('milk', ''),
      '# milk': ('milk', ''),
      'milk #2 #3': ('milk #3', '2'),
      '#2': ('', '2'),
      'rice #${'1' * 30}': ('rice', '1' * 20),
      'eggs #${'🥚' * 25}': ('eggs', '🥚' * 20),
    };
    for (final MapEntry(key: text, value: (name, amount)) in cases.entries) {
      final entry = ItemEntry.parse(text);
      expect((entry.name, entry.amount), (name, amount), reason: text);
    }
  });
}
