import 'dart:async';
import 'dart:js_interop';

import '../models/shop_metadata.dart';
import 'location_source.dart';

@JS('SeldonLocation')
external _SeldonLocation get _location;

extension type _SeldonLocation(JSObject _) implements JSObject {
  external JSPromise<JSBoolean> hasPermission();
  external JSPromise<JSBoolean> requestPermission();
  external JSPromise<_Position?> currentPosition();
  external int watchPosition(JSFunction onFix);
  external void clearWatch(int watch);
}

extension type _Position(JSObject _) implements JSObject {
  external double get latitude;
  external double get longitude;
  external double? get accuracy;
}

Future<bool> hasPermission() async =>
    (await _location.hasPermission().toDart).toDart;

Future<bool> requestPermission() async =>
    (await _location.requestPermission().toDart).toDart;

Future<PositionFix?> currentPosition() async {
  final position = await _location.currentPosition().toDart;
  return position == null ? null : _fix(position);
}

PositionFix _fix(_Position position) => PositionFix(
  GeoPoint(position.latitude, position.longitude),
  position.accuracy,
  DateTime.now(),
);

Stream<PositionFix> watchPosition() {
  int? watch;
  late final StreamController<PositionFix> fixes;
  fixes = StreamController(
    onListen: () => watch = _location.watchPosition(
      ((_Position position) => fixes.add(_fix(position))).toJS,
    ),
    onCancel: () {
      final active = watch;
      if (active != null) _location.clearWatch(active);
      return fixes.close();
    },
  );
  return fixes.stream;
}
