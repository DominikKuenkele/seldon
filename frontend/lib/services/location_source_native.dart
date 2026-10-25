import '../models/shop_metadata.dart';
import 'location_source.dart';

Future<bool> hasPermission() => throw UnsupportedError('only on web');

Future<bool> requestPermission() => throw UnsupportedError('only on web');

Future<GeoPoint?> currentPosition() => throw UnsupportedError('only on web');

Stream<PositionFix> watchPosition() => throw UnsupportedError('only on web');
