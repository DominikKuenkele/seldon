import 'dart:js_interop';

import '../models/shop_metadata.dart';

@JS('SeldonLocation')
external _SeldonLocation get _location;

extension type _SeldonLocation(JSObject _) implements JSObject {
  external JSPromise<JSBoolean> hasPermission();
  external JSPromise<JSBoolean> requestPermission();
  external JSPromise<_Position?> currentPosition();
}

extension type _Position(JSObject _) implements JSObject {
  external double get latitude;
  external double get longitude;
}

Future<bool> hasPermission() async =>
    (await _location.hasPermission().toDart).toDart;

Future<bool> requestPermission() async =>
    (await _location.requestPermission().toDart).toDart;

Future<GeoPoint?> currentPosition() async {
  final position = await _location.currentPosition().toDart;
  if (position == null) return null;
  return GeoPoint(position.latitude, position.longitude);
}
