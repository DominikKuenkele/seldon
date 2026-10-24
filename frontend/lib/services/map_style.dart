import 'package:flutter/services.dart';

import 'server_config.dart';

const _devMapUrl = String.fromEnvironment('MAP_URL');

/// The server hosts the tiles (`/tiles`) and the style's fonts and icons (`/map`).
Future<String> loadMapStyle(String languageCode) async {
  final language = languageCode == 'de' ? 'de' : 'en';
  final template = await rootBundle.loadString(
    'assets/map/style_$language.json',
  );
  return template.replaceAll(
    '{map}',
    _devMapUrl.isNotEmpty ? _devMapUrl : ServerConfig.url,
  );
}
