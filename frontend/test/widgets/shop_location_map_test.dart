import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/constants/app_styles.dart';
import 'package:seldon/l10n/l10n.dart';
import 'package:seldon/models/shop_metadata.dart';
import 'package:seldon/services/shop_location_service.dart';
import 'package:seldon/widgets/shop_location_map.dart';

void main() {
  test('at the equator zoom 0 shows the whole earth on 512 pixels', () {
    expect(
      metersToPixels(40075016.686, latitude: 0, zoom: 0),
      closeTo(512, 1e-6),
    );
  });

  test('each zoom level doubles the size', () {
    final at15 = metersToPixels(150, latitude: 51.34, zoom: 15);
    expect(
      metersToPixels(150, latitude: 51.34, zoom: 16),
      closeTo(2 * at15, 1e-9),
    );
  });

  test('the shop area fits the 240 pixel map at zoom 15.5 in Leipzig', () {
    expect(
      metersToPixels(shopRadiusMeters, latitude: 51.34, zoom: 15.5),
      inInclusiveRange(80, 120),
    );
  });

  test('a pin within a few metres counts as on the saved location', () {
    const saved = GeoPoint(51.34, 12.37);
    expect(isAtLocation(const GeoPoint(51.34001, 12.37001), saved), isTrue);
    expect(isAtLocation(const GeoPoint(51.3401, 12.37), saved), isFalse);
    expect(isAtLocation(saved, null), isFalse);
  });

  Future<Size> showDot(WidgetTester tester, double accuracyRadius) async {
    await tester.pumpWidget(
      Center(child: UserLocationDot(accuracyRadius: accuracyRadius)),
    );
    return tester.getSize(find.byType(UserLocationDot));
  }

  testWidgets('the accuracy circle spans the accuracy around the dot', (
    tester,
  ) async {
    expect(await showDot(tester, 30), const Size.square(60));
    expect(find.byKey(const ValueKey('accuracy')), findsOneWidget);
  });

  testWidgets('a circle smaller than the dot is left out', (tester) async {
    const dot = Size.square(UserLocationDot.dotSize);
    expect(await showDot(tester, 5), dot);
    expect(find.byKey(const ValueKey('accuracy')), findsNothing);
  });

  test('a tap near the dot hits it, one further off does not', () {
    const dot = Offset(100, 100);
    expect(hitsDot(const Offset(118, 110), dot), isTrue);
    expect(hitsDot(const Offset(130, 100), dot), isFalse);
    expect(hitsDot(dot, null), isFalse);
  });

  group('following zooms so the accuracy circle fits', () {
    const latitude = 51.34;
    const side = 240.0;

    test('a rough fix shows its whole area', () {
      final zoom = followZoom(500, latitude: latitude, shortestSide: side);
      expect(zoom, lessThan(15.5));
      expect(
        metersToPixels(500, latitude: latitude, zoom: zoom),
        closeTo(side / 2 * 0.8, 1e-6),
      );
    });

    test(
      'a precise fix, or one without accuracy, goes no closer than a shop',
      () {
        expect(followZoom(3, latitude: latitude, shortestSide: side), 15.5);
        expect(followZoom(null, latitude: latitude, shortestSide: side), 15.5);
      },
    );

    test('a very rough fix zooms out no further than the whole world', () {
      expect(followZoom(5e6, latitude: latitude, shortestSide: side), 3);
    });
  });

  testWidgets('the locate button is blue while following', (tester) async {
    var pressed = 0;
    Future<void> show({required bool following}) => tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Center(
          child: LocateButton(following: following, onPressed: () => pressed++),
        ),
      ),
    );

    await show(following: false);
    expect(
      tester.widget<Icon>(find.byIcon(Icons.location_searching)).color,
      AppStyles.textGray,
    );

    await show(following: true);
    expect(
      tester.widget<Icon>(find.byIcon(Icons.my_location)).color,
      AppStyles.userLocation,
    );
    await tester.tap(find.byTooltip('Show my position'));
    expect(pressed, 1);
  });
}
