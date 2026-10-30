import 'package:flutter_test/flutter_test.dart';
import 'package:seldon/models/item.dart';

void main() {
  final suggestions = [
    Item(id: 'catalog-oat', name: 'Hafermilch'),
    Item(id: 'catalog-milk', name: 'Milch'),
  ];

  test('a typed name takes the suggestion with exactly that name', () {
    expect(suggestionNamed(suggestions, ' milch ')?.id, 'catalog-milk');
    expect(suggestionNamed(suggestions, 'HAFERMILCH')?.id, 'catalog-oat');
  });

  test('a name that only starts like a suggestion takes none', () {
    expect(suggestionNamed(suggestions, 'Mil'), isNull);
    expect(suggestionNamed(suggestions, 'Milchreis'), isNull);
    expect(suggestionNamed(const [], 'Milch'), isNull);
  });
}
