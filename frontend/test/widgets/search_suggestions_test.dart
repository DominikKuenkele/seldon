import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/models/item.dart';
import 'package:seldon/widgets/search_suggestions.dart';

Future<void> pumpSuggestions(WidgetTester tester, List<String> names) =>
    tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: SearchSuggestions(
              items: [for (final name in names) Item(id: name, name: name)],
              availableHeight: 600,
              onSelect: (_) {},
              onDelete: (_) {},
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('the best match sits closest to the input field below', (
    tester,
  ) async {
    await pumpSuggestions(tester, ['Milch', 'Hafer Milch', 'Hafermilch']);

    final best = tester.getCenter(find.text('Milch')).dy;
    final second = tester.getCenter(find.text('Hafer Milch')).dy;
    final third = tester.getCenter(find.text('Hafermilch')).dy;
    expect(best, greaterThan(second));
    expect(second, greaterThan(third));
  });

  testWidgets('dividers separate the rows but not the best match from the '
      'input field', (tester) async {
    await pumpSuggestions(tester, ['Milch', 'Hafer Milch', 'Hafermilch']);

    expect(find.byType(Divider), findsNWidgets(2));
    final lowestDivider = [
      for (var i = 0; i < 2; i++)
        tester.getCenter(find.byType(Divider).at(i)).dy,
    ].reduce((a, b) => a > b ? a : b);
    expect(lowestDivider, lessThan(tester.getTopLeft(find.text('Milch')).dy));
  });
}
