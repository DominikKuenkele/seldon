import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/l10n/l10n.dart';
import 'package:seldon/widgets/selection_sheet.dart';
import 'package:seldon/widgets/shop_location_sheet.dart';

Widget app(Widget body) => MaterialApp(
  localizationsDelegates: const [
    AppLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: body),
);

void main() {
  testWidgets('without a location it can only be set from the position', (
    tester,
  ) async {
    var used = 0;
    await tester.pumpWidget(
      app(
        ShopLocationSheet(
          shopName: 'Market',
          hasLocation: false,
          onUseCurrent: () => used++,
          onRemove: () {},
        ),
      ),
    );

    expect(find.text('Not set'), findsOneWidget);
    expect(find.text('Remove location'), findsNothing);
    await tester.tap(find.text('Use current position'));
    expect(used, 1);
  });

  testWidgets('with a location it shows so and offers removing it', (
    tester,
  ) async {
    var removed = 0;
    await tester.pumpWidget(
      app(
        ShopLocationSheet(
          shopName: 'Market',
          hasLocation: true,
          onUseCurrent: () {},
          onRemove: () => removed++,
        ),
      ),
    );

    expect(find.text('Set'), findsOneWidget);
    await tester.tap(find.text('Remove location'));
    expect(removed, 1);
  });

  testWidgets('a shop row opens its location sheet', (tester) async {
    final opened = <String>[];
    await tester.pumpWidget(
      app(
        SelectionSheet<String>(
          title: 'Shops',
          emptyText: 'None',
          createLabel: 'Create',
          createHint: 'Name',
          items: const ['Market', 'Bakery'],
          isLoading: false,
          getLabel: (name) => name,
          getId: (name) => name,
          icon: Icons.store,
          onSelect: (_) {},
          onLocation: opened.add,
          hasLocation: (name) => name == 'Market',
        ),
      ),
    );

    expect(find.byIcon(Icons.location_on), findsOneWidget);
    expect(find.byIcon(Icons.location_off_outlined), findsOneWidget);
    await tester.tap(find.byIcon(Icons.location_off_outlined));
    expect(opened, ['Bakery']);
  });
}
