import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/l10n/l10n.dart';
import 'package:seldon/models/shop_metadata.dart';
import 'package:seldon/services/location_source.dart';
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

class FakeLocation implements LocationSource {
  bool permitted;
  final bool grantOnRequest;
  int permissionRequests = 0;
  final fixes = StreamController<PositionFix>.broadcast(sync: true);

  FakeLocation({this.permitted = true, this.grantOnRequest = true}) {
    addTearDown(close);
  }

  bool get watching => fixes.hasListener;

  Future<void> close() => fixes.close();

  @override
  Future<bool> hasPermission() async => permitted;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return permitted = grantOnRequest;
  }

  @override
  Future<PositionFix?> currentPosition({required double accurateTo}) async =>
      null;

  @override
  Stream<PositionFix> watchPosition() => fixes.stream;
}

PositionFix fix(GeoPoint point, double accuracy) =>
    PositionFix(point, accuracy, DateTime.now());

bool isEnabled(WidgetTester tester, String label) => tester
    .widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text(label),
        matching: find.bySubtype<ButtonStyleButton>(),
      ),
    )
    .enabled;

class MapSeen {
  bool following = false;
  late VoidCallback gesture;
  late VoidCallback locate;
}

ShopMapBuilder fakeMap(
  void Function(ValueChanged<GeoPoint> onCentreChanged) onBuilt, {
  List<GeoPoint?>? shown,
  List<PositionFix?>? positions,
  MapSeen? seen,
}) =>
    ({
      required location,
      required position,
      required following,
      required onCentreChanged,
      required onGesture,
      required onLocate,
    }) {
      shown?.add(location);
      positions?.add(position);
      seen
        ?..following = following
        ..gesture = onGesture
        ..locate = onLocate;
      onBuilt(onCentreChanged);
      return const SizedBox.expand();
    };

ShopLocationSheet sheet({
  GeoPoint? location,
  LocationSource? locationSource,
  ValueChanged<GeoPoint>? onUseCurrent,
  ValueChanged<GeoPoint>? onPick,
  VoidCallback? onRemove,
  ShopMapBuilder? mapBuilder,
}) => ShopLocationSheet(
  shopName: 'Market',
  location: location,
  locationSource: locationSource ?? FakeLocation(),
  onUseCurrent: onUseCurrent ?? (_) {},
  onPick: onPick ?? (_) {},
  onRemove: onRemove ?? () {},
  mapBuilder: mapBuilder ?? fakeMap((_) {}),
);

void main() {
  testWidgets('opening asks for location access and shows the position', (
    tester,
  ) async {
    final source = FakeLocation(permitted: false);
    final positions = <PositionFix?>[];
    await tester.pumpWidget(
      app(
        sheet(
          locationSource: source,
          mapBuilder: fakeMap((_) {}, positions: positions),
        ),
      ),
    );
    await tester.pump();

    expect(source.permissionRequests, 1);
    expect(source.watching, isTrue);
    final found = fix(market, 12);
    source.fixes.add(found);
    await tester.pump();
    expect(positions.last, same(found));
  });

  testWidgets('the current position is the one the map shows', (tester) async {
    final source = FakeLocation();
    final used = <GeoPoint>[];
    await tester.pumpWidget(
      app(sheet(locationSource: source, onUseCurrent: used.add)),
    );
    await tester.pump();

    const actual = GeoPoint(52.5201, 13.4001);
    source.fixes
      ..add(fix(market, 60))
      ..add(fix(actual, 5))
      ..add(fix(market, 60));
    await tester.pump();
    expect(isEnabled(tester, 'Remove location'), isFalse);
    await tester.tap(find.text('Use current position'));
    expect(used, [actual]);
  });

  testWidgets('before a fix the current position cannot be used yet', (
    tester,
  ) async {
    await tester.pumpWidget(app(sheet()));
    await tester.pump();

    expect(isEnabled(tester, 'Use current position'), isFalse);
  });

  testWidgets('without access the position is not followed', (tester) async {
    final source = FakeLocation(permitted: false, grantOnRequest: false);
    await tester.pumpWidget(app(sheet(locationSource: source)));
    await tester.pump();

    expect(source.permissionRequests, 1);
    expect(source.watching, isFalse);
    expect(isEnabled(tester, 'Use current position'), isFalse);
  });

  testWidgets('the sheet keeps its height, so the map stays in place', (
    tester,
  ) async {
    final seen = MapSeen();
    final source = FakeLocation();
    late ValueChanged<GeoPoint> moveMap;
    Widget withLocation(GeoPoint? location) => app(
      Align(
        alignment: Alignment.bottomCenter,
        child: sheet(
          location: location,
          locationSource: source,
          mapBuilder: fakeMap(
            (onCentreChanged) => moveMap = onCentreChanged,
            seen: seen,
          ),
        ),
      ),
    );
    Size sheetSize() => tester.getSize(find.byType(ShopLocationSheet));
    await tester.pumpWidget(withLocation(null));
    await tester.pump();
    final following = sheetSize();

    source.fixes.add(fix(market, 5));
    await tester.pump();
    expect(sheetSize(), following);

    seen.gesture();
    moveMap(const GeoPoint(52.5, 13.4));
    await tester.pump();
    expect(sheetSize(), following);

    await tester.pumpWidget(withLocation(market));
    expect(sheetSize(), following);
  });

  testWidgets('the position is only followed in the foreground', (
    tester,
  ) async {
    final source = FakeLocation();
    await tester.pumpWidget(app(sheet(locationSource: source)));
    await tester.pump();
    expect(source.watching, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(source.watching, isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(source.watching, isTrue);
    expect(source.permissionRequests, 0);
  });

  testWidgets('a shop without a location follows the position until a '
      'gesture', (tester) async {
    final seen = MapSeen();
    late ValueChanged<GeoPoint> moveMap;
    await tester.pumpWidget(
      app(
        sheet(
          mapBuilder: fakeMap(
            (onCentreChanged) => moveMap = onCentreChanged,
            seen: seen,
          ),
        ),
      ),
    );
    await tester.pump();
    final pick = find.text("Use the pin's position");

    expect(seen.following, isTrue);
    moveMap(market);
    await tester.pump();
    expect(pick, findsNothing, reason: 'the pin is the position');

    seen.gesture();
    await tester.pump();
    expect(seen.following, isFalse);
    expect(find.text('Use current position'), findsNothing);
    expect(isEnabled(tester, "Use the pin's position"), isTrue);
  });

  testWidgets('a saved location is not followed until asked to', (
    tester,
  ) async {
    final seen = MapSeen();
    await tester.pumpWidget(
      app(
        sheet(
          location: market,
          mapBuilder: fakeMap((_) {}, seen: seen),
        ),
      ),
    );
    await tester.pump();
    expect(seen.following, isFalse);

    seen.locate();
    await tester.pumpAndSettle();
    expect(seen.following, isTrue);
  });

  testWidgets('saving a location ends following', (tester) async {
    final seen = MapSeen();
    final source = FakeLocation();
    Widget withLocation(GeoPoint? location) => app(
      sheet(
        location: location,
        locationSource: source,
        mapBuilder: fakeMap((_) {}, seen: seen),
      ),
    );
    await tester.pumpWidget(withLocation(null));
    await tester.pump();
    expect(seen.following, isTrue);

    await tester.pumpWidget(withLocation(market));
    expect(seen.following, isFalse);
  });

  testWidgets('locating without access says so', (tester) async {
    final seen = MapSeen();
    await tester.pumpWidget(
      app(
        sheet(
          location: market,
          locationSource: FakeLocation(permitted: false, grantOnRequest: false),
          mapBuilder: fakeMap((_) {}, seen: seen),
        ),
      ),
    );
    await tester.pump();

    seen.locate();
    await tester.pumpAndSettle();
    expect(seen.following, isFalse);
    expect(find.text('Location access was not granted'), findsOneWidget);
  });

  testWidgets('closing the sheet stops following the position', (tester) async {
    final source = FakeLocation();
    await tester.pumpWidget(app(sheet(locationSource: source)));
    await tester.pump();

    await tester.pumpWidget(app(const SizedBox()));
    expect(source.watching, isFalse);
  });

  testWidgets('with a location it shows so and offers removing it', (
    tester,
  ) async {
    var removed = 0;
    await tester.pumpWidget(
      app(sheet(location: market, onRemove: () => removed++)),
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
        sheet(
          location: market,
          onPick: picked.add,
          mapBuilder: fakeMap(
            (onCentreChanged) => moveMap = onCentreChanged,
            shown: shown,
          ),
        ),
      ),
    );
    const pick = "Use the pin's position";

    expect(shown.last, market);
    expect(isEnabled(tester, pick), isFalse);

    moveMap(const GeoPoint(52.52001, 13.40001));
    await tester.pump();
    expect(isEnabled(tester, pick), isFalse);

    const moved = GeoPoint(52.5, 13.4);
    moveMap(moved);
    await tester.pump();
    await tester.tap(find.text(pick));
    expect(picked, [moved]);
  });

  testWidgets('without a location any pin can be saved', (tester) async {
    final seen = MapSeen();
    late ValueChanged<GeoPoint> moveMap;
    await tester.pumpWidget(
      app(
        sheet(
          mapBuilder: fakeMap(
            (onCentreChanged) => moveMap = onCentreChanged,
            seen: seen,
          ),
        ),
      ),
    );

    seen.gesture();
    moveMap(market);
    await tester.pump();
    expect(isEnabled(tester, "Use the pin's position"), isTrue);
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
