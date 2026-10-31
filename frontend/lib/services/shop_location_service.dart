import 'dart:math';

import '../models/shop_metadata.dart';
import 'location_source.dart';
import 'shopping_lists.dart';

const shopRadiusMeters = 100.0;

const _earthRadiusMeters = 6371000.0;

double distanceMeters(GeoPoint from, GeoPoint to) {
  double radians(double degrees) => degrees * pi / 180;
  final latitudeDelta = radians(to.latitude - from.latitude);
  final longitudeDelta = radians(to.longitude - from.longitude);
  final a =
      pow(sin(latitudeDelta / 2), 2) +
      cos(radians(from.latitude)) *
          cos(radians(to.latitude)) *
          pow(sin(longitudeDelta / 2), 2);
  return 2 * _earthRadiusMeters * asin(min(1, sqrt(a)));
}

/// The closest shop whose area holds the position. No nearest-shop fallback:
/// outside every area there is no match.
ShopMetadata? matchShop(GeoPoint position, List<ShopMetadata> shops) {
  ShopMetadata? match;
  var matchDistance = double.infinity;
  for (final shop in shops) {
    final location = shop.location;
    if (location == null) continue;
    final distance = distanceMeters(position, location);
    if (distance <= shopRadiusMeters && distance < matchDistance) {
      match = shop;
      matchDistance = distance;
    }
  }
  return match;
}

class ShopLocationService {
  final ShoppingLists _lists;
  final LocationSource _source;
  bool _checking = false;

  ShopLocationService(this._lists, {LocationSource? source})
    : _source = source ?? PlatformLocationSource();

  /// Without permission or a usable fix nothing changes, and the manual choice
  /// stays. A fix rougher than a shop's area could be in another shop, or
  /// outside all of them while the user stands in one.
  Future<void> check() async {
    if (_checking || _lists.isLoadingLists) return;
    _checking = true;
    try {
      if (!await _source.hasPermission()) return;
      final position = await _source.currentPosition(
        accurateTo: shopRadiusMeters,
      );
      if (position == null ||
          (position.accuracyMeters ?? 0) > shopRadiusMeters) {
        return;
      }
      final shop = matchShop(position.point, _lists.shops);
      if (shop == null) {
        _lists.clearManualShopChoice();
      } else {
        _lists.autoSelectShop(shop.id);
      }
    } finally {
      _checking = false;
    }
  }
}
