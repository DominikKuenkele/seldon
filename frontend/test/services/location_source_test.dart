import 'package:flutter_test/flutter_test.dart';
import 'package:seldon/models/shop_metadata.dart';
import 'package:seldon/services/location_source.dart';

const here = GeoPoint(51.34, 12.37);
final start = DateTime(2026, 10, 25, 12);

PositionFix fix(double? accuracy, {int afterSeconds = 0}) =>
    PositionFix(here, accuracy, start.add(Duration(seconds: afterSeconds)));

void main() {
  test('the first fix is taken, whatever its accuracy', () {
    final first = fix(null);
    expect(preferredFix(null, first), same(first));
  });

  test('a more accurate fix replaces the current one', () {
    final precise = fix(8, afterSeconds: 1);
    expect(preferredFix(fix(40), precise), same(precise));
  });

  test('a rough fix shortly after a precise one is ignored', () {
    final precise = fix(8);
    expect(preferredFix(precise, fix(40, afterSeconds: 2)), same(precise));
    expect(preferredFix(precise, fix(null, afterSeconds: 2)), same(precise));
  });

  test('a rough fix replaces a precise one that has become outdated', () {
    final rough = fix(40, afterSeconds: 11);
    expect(preferredFix(fix(8), rough), same(rough));
  });
}
