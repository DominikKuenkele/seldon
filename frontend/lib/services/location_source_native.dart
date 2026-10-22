import '../models/shop_metadata.dart';

Future<bool> hasPermission() => throw UnsupportedError('only on web');

Future<bool> requestPermission() => throw UnsupportedError('only on web');

Future<GeoPoint?> currentPosition() => throw UnsupportedError('only on web');
