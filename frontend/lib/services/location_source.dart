import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/shop_metadata.dart';
import 'location_source_web.dart'
    if (dart.library.io) 'location_source_native.dart'
    as platform;

abstract class LocationSource {
  Future<bool> hasPermission();

  Future<bool> requestPermission();

  /// Null when there is no fix, so a failure never needs handling by callers.
  Future<GeoPoint?> currentPosition();
}

/// The platform's own location: the browser on web, the system `LocationManager`
/// on Android (no Play Services). Nothing is read without permission.
class PlatformLocationSource implements LocationSource {
  static const _channel = MethodChannel('seldon/location');

  bool get _supported =>
      kIsWeb || defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<bool> hasPermission() async {
    if (!_supported) return false;
    if (kIsWeb) return platform.hasPermission();
    return await _call<bool>('hasPermission') ?? false;
  }

  @override
  Future<bool> requestPermission() async {
    if (!_supported) return false;
    if (kIsWeb) return platform.requestPermission();
    return await _call<bool>('requestPermission') ?? false;
  }

  @override
  Future<GeoPoint?> currentPosition() async {
    if (!_supported) return null;
    if (kIsWeb) return platform.currentPosition();
    final position = await _call<Map<Object?, Object?>>('currentPosition');
    if (position == null) return null;
    return GeoPoint(
      (position['latitude'] as num).toDouble(),
      (position['longitude'] as num).toDouble(),
    );
  }

  Future<T?> _call<T>(String method) async {
    try {
      return await _channel.invokeMethod<T>(method);
    } on PlatformException {
      return null;
    }
  }
}
