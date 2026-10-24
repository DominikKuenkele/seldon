import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/l10n/l10n.dart';
import 'package:seldon/models/shop_metadata.dart';
import 'package:seldon/widgets/selection_sheet.dart';
import 'package:seldon/widgets/shop_location_map.dart';
import 'package:seldon/widgets/shop_location_sheet.dart';

Widget app(Widget body) => MaterialApp(
  localizationsDelegates: const [
    AppLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: body),
);

const market = GeoPoint(52.52, 13.40);

ShopMapBuilder fakeMap(
  void Function(ValueChanged<GeoPoint> onCentreChanged) onBuilt, {
  List<GeoPoint?>? shown,
}) => (location, onCentreChanged) {
  shown?.add(location);
  onBuilt(onCentreChanged);
  return const SizedBox.expand();
};

void main() {
  testWidgets('without a location it can only be set from the position', (
    tester,
  ) async {
    var used = 0;
    await tester.pumpWidget(
      app(
        ShopLocationSheet(
          shopName: 'Market',
          location: null,
          onUseCurrent: () => used++,
          onPick: (_) {},
          onRemove: () {},
          mapBuilder: fakeMap((_) {}),
        ),
      ),
    );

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
          location: market,
          onUseCurrent: () {},
          onPick: (_) {},
          onRemove: () => removed++,
          mapBuilder: fakeMap((_) {}),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Remove location'));
    await tester.tap(find.text('Remove location'));
    expect(removed, 1);
  });

  testWidgets('the pin can be saved only away from the saved location', (
    tester,
  ) async {
    final shown = <GeoPoint?>[];
    final picked = <GeoPoint>[];
    late ValueChanged<GeoPoint> moveMap;
    await tester.pumpWidget(
      app(
        ShopLocationSheet(
          shopName: 'Market',
          location: market,
          onUseCurrent: () {},
          onPick: picked.add,
          onRemove: () {},
          mapBuilder: fakeMap(
            (onCentreChanged) => moveMap = onCentreChanged,
            shown: shown,
          ),
        ),
      ),
    );
    final pick = find.text("Use the pin's position");

    expect(shown.last, market);
    expect(pick, findsNothing);

    moveMap(const GeoPoint(52.52001, 13.40001));
    await tester.pump();
    expect(pick, findsNothing);

    const moved = GeoPoint(52.5, 13.4);
    moveMap(moved);
    await tester.pump();
    await tester.tap(pick);
    expect(picked, [moved]);
  });

  testWidgets('without a location any pin can be saved', (tester) async {
    late ValueChanged<GeoPoint> moveMap;
    await tester.pumpWidget(
      app(
        ShopLocationSheet(
          shopName: 'Market',
          location: null,
          onUseCurrent: () {},
          onPick: (_) {},
          onRemove: () {},
          mapBuilder: fakeMap((onCentreChanged) => moveMap = onCentreChanged),
        ),
      ),
    );

    moveMap(market);
    await tester.pump();
    expect(find.text("Use the pin's position"), findsOneWidget);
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
