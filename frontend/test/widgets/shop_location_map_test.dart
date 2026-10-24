import 'package:flutter_test/flutter_test.dart';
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
}
