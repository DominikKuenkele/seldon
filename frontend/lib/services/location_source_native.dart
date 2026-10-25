import 'location_source.dart';

Future<bool> hasPermission() => throw UnsupportedError('only on web');

Future<bool> requestPermission() => throw UnsupportedError('only on web');

Future<PositionFix?> currentPosition() => throw UnsupportedError('only on web');

Stream<PositionFix> watchPosition() => throw UnsupportedError('only on web');
