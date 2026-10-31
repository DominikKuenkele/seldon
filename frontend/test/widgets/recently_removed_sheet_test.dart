import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/l10n/l10n.dart';
import 'package:seldon/models/removed_item.dart';
import 'package:seldon/widgets/recently_removed_sheet.dart';

RemovedItem removed(String name, RemovalReason reason, int minutesAgo) =>
    RemovedItem(
      id: name,
      basketId: 'weekly',
      name: name,
      amount: name == 'Milk' ? '2' : '',
      canonicalItemId: '',
      reason: reason,
      removedAt: DateTime.now().subtract(Duration(minutes: minutesAgo)),
    );

void main() {
  late ValueNotifier<List<RemovedItem>> items;

  setUp(() {
    items = ValueNotifier([
      removed('Milk', RemovalReason.consumed, 3),
      removed('Candles', RemovalReason.deleted, 0),
      removed('Bread', RemovalReason.elsewhere, 1),
    ]);
  });

  Future<void> openSheet(WidgetTester tester, {String locale = 'en'}) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              builder: (_) => RecentlyRemovedSheet(
                listenable: items,
                items: () => items.value,
                onRestore: (item) => items.value = [
                  for (final other in items.value)
                    if (other != item) other,
                ],
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('says what happened to each item and when', (tester) async {
    await openSheet(tester);

    expect(find.text('Recently removed'), findsOneWidget);
    expect(find.text('ticked off · 3 min ago'), findsOneWidget);
    expect(find.text('deleted · just now'), findsOneWidget);
    expect(find.text('removed on another device · 1 min ago'), findsOneWidget);
    expect(find.text('2'), findsOneWidget, reason: 'the amount it had');
  });

  testWidgets('is translated', (tester) async {
    await openSheet(tester, locale: 'de');

    expect(find.text('Zuletzt entfernt'), findsOneWidget);
    expect(find.text('abgehakt · vor 3 Min.'), findsOneWidget);
  });

  testWidgets('putting an item back takes it off the sheet, and the sheet '
      'closes once nothing is left', (tester) async {
    await openSheet(tester);

    await tester.tap(find.text('Candles'));
    await tester.pumpAndSettle();
    expect(find.text('Candles'), findsNothing);
    expect(find.text('Milk'), findsOneWidget);

    await tester.tap(find.byTooltip('Put back on the list').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Put back on the list').first);
    await tester.pumpAndSettle();

    expect(find.text('Recently removed'), findsNothing);
  });

  testWidgets('the button shows how many items can be put back', (
    tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: RecentlyRemovedButton(count: 3, onPressed: () => opened++),
        ),
      ),
    );

    expect(find.text('3'), findsOneWidget);
    final button = tester.getRect(find.byType(FloatingActionButton));
    final count = tester.getCenter(find.text('3'));
    expect(
      count.dx,
      inInclusiveRange(button.center.dx, button.right),
      reason: 'on the bottom-right corner of the visible button',
    );
    expect(count.dy, inInclusiveRange(button.center.dy, button.bottom));
    await tester.tap(find.byTooltip('Recently removed'));
    expect(opened, 1);
  });
}
