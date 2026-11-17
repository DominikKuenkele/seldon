import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/l10n/l10n.dart';
import 'package:seldon/widgets/shop_ordered_list.dart';

Future<void> pumpList(
  WidgetTester tester,
  List<String> names, {
  required int sortedCount,
  String locale = 'en',
}) => tester.pumpWidget(
  MaterialApp(
    locale: Locale(locale),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: ShopOrderedList(
        itemCount: names.length,
        sortedCount: sortedCount,
        itemBuilder: (context, index, aboveDivider) => SizedBox(
          height: 48,
          child: Text(aboveDivider ? '${names[index]} ^' : names[index]),
        ),
      ),
    ),
  ),
);

double top(WidgetTester tester, Finder finder) => tester.getTopLeft(finder).dy;

void main() {
  testWidgets('the divider sits between the sorted items below and the rest '
      'above', (tester) async {
    await pumpList(tester, ['Milk', 'Bread', 'Candles'], sortedCount: 2);

    final divider = top(tester, find.byType(UnsortedDivider));
    expect(top(tester, find.text('Milk')), greaterThan(divider));
    expect(top(tester, find.text('Bread')), greaterThan(divider));
    expect(top(tester, find.text('Candles ^')), lessThan(divider));
    expect(
      top(tester, find.text('Milk')),
      greaterThan(top(tester, find.text('Bread'))),
      reason: 'the shop\'s first item is closest to the input field',
    );
  });

  testWidgets('arrows on both sides of the label point up to the unsorted '
      'items', (tester) async {
    await pumpList(tester, ['Milk', 'Candles'], sortedCount: 1);

    final arrows = find.descendant(
      of: find.byType(UnsortedDivider),
      matching: find.byIcon(Icons.arrow_upward),
    );
    expect(arrows, findsNWidgets(2));
    final label = find.textContaining('Not sorted yet');
    expect(
      tester.getCenter(arrows.first).dx,
      lessThan(tester.getCenter(label).dx),
    );
    expect(
      tester.getCenter(arrows.last).dx,
      greaterThan(tester.getCenter(label).dx),
    );
  });

  testWidgets('only the item right above the divider is told so', (
    tester,
  ) async {
    await pumpList(tester, [
      'Milk',
      'Bread',
      'Candles',
      'Matches',
    ], sortedCount: 2);

    expect(find.text('Candles ^'), findsOneWidget);
    expect(find.textContaining('^'), findsOneWidget);
  });

  testWidgets('without anything learned, or with everything sorted, there is '
      'no divider', (tester) async {
    await pumpList(tester, ['Milk', 'Bread'], sortedCount: 0);
    expect(find.byType(UnsortedDivider), findsNothing);

    await pumpList(tester, ['Milk', 'Bread'], sortedCount: 2);
    expect(find.byType(UnsortedDivider), findsNothing);
    expect(find.text('Milk'), findsOneWidget);
    expect(find.text('Bread'), findsOneWidget);
  });

  testWidgets('tapping the label explains it', (tester) async {
    await pumpList(tester, ['Milk', 'Candles'], sortedCount: 1);

    await tester.tap(find.textContaining('Not sorted yet'));
    await tester.pump();

    expect(
      find.text('Seldon learns where these go once you buy them here'),
      findsOneWidget,
    );
  });

  testWidgets('the label is translated', (tester) async {
    await pumpList(tester, ['Milch', 'Kerzen'], sortedCount: 1, locale: 'de');

    expect(find.textContaining('Noch nicht sortiert'), findsOneWidget);
  });
}
