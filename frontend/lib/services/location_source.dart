import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/shop_metadata.dart';
import 'location_source_web.dart'
    if (dart.library.io) 'location_source_native.dart'
    as platform;

class PositionFix {
  final GeoPoint point;
  final double? accuracyMeters;
  final DateTime receivedAt;

  const PositionFix(this.point, this.accuracyMeters, this.receivedAt);
}

const _fixOutdatedAfter = Duration(seconds: 10);

/// Devices report rough fixes (network, a first GPS fix) between precise ones; a
/// rough one only replaces a precise one that has become outdated.
PositionFix preferredFix(PositionFix? current, PositionFix next) {
  if (current == null) return next;
  final currentAccuracy = current.accuracyMeters ?? double.infinity;
  final nextAccuracy = next.accuracyMeters ?? double.infinity;
  final outdated =
      next.receivedAt.difference(current.receivedAt) > _fixOutdatedAfter;
  return nextAccuracy <= currentAccuracy || outdated ? next : current;
}

abstract class LocationSource {
  Future<bool> hasPermission();

  Future<bool> requestPermission();

  /// Null when there is no fix, so a failure never needs handling by callers. Waits
  /// for a fix within [accurateTo] meters while any provider may still deliver one,
  /// else returns the most accurate.
  Future<PositionFix?> currentPosition({required double accurateTo});

  Stream<PositionFix> watchPosition();
}

/// The platform's own location: the browser on web, the system `LocationManager`
/// on Android (no Play Services). Nothing is read without permission.
class PlatformLocationSource implements LocationSource {
  static const _channel = MethodChannel('seldon/location');
  static const _updates = EventChannel('seldon/location/updates');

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
  Future<PositionFix?> currentPosition({required double accurateTo}) async {
    if (!_supported) return null;
    if (kIsWeb) return platform.currentPosition();
    final position = await _call<Map<Object?, Object?>>('currentPosition', {
      'accurateTo': accurateTo,
    });
    return position == null ? null : _fix(position);
  }

  @override
  Stream<PositionFix> watchPosition() {
    if (!_supported) return const Stream.empty();
    if (kIsWeb) return platform.watchPosition();
    return _updates
        .receiveBroadcastStream()
        .handleError((Object _) {}, test: (error) => error is PlatformException)
        .map((update) => _fix(update as Map<Object?, Object?>));
  }

  static PositionFix _fix(Map<Object?, Object?> fix) => PositionFix(
    GeoPoint(
      (fix['latitude'] as num).toDouble(),
      (fix['longitude'] as num).toDouble(),
    ),
    (fix['accuracy'] as num?)?.toDouble(),
    DateTime.now(),
  );

  Future<T?> _call<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException {
      return null;
    }
  }
}
