import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'key_value_store.dart';

class ServerConfig {
  static const String _builtIn = String.fromEnvironment('API_URL');
  static const String _chosenKey = 'server_url';
  static const KeyValueStore _storage = SecureKeyValueStore();

  static String? _chosen;

  static bool get isChoosable => !kIsWeb;

  static String get defaultUrl => _builtIn.isNotEmpty
      ? normalize(_builtIn)!
      : (kIsWeb ? Uri.base.origin : '');

  static String get url => _chosen ?? defaultUrl;

  static String get apiUrl => apiUrlOf(url);

  static String apiUrlOf(String serverUrl) => '$serverUrl/api';

  static Future<void> load() async {
    if (!isChoosable) return;
    if (_builtIn.isEmpty) {
      throw StateError(
        'Built without a server: pass --dart-define=API_URL=https://…',
      );
    }
    _chosen = await _storage.read(_chosenKey);
  }

  static Future<void> choose(String? url) async {
    _chosen = url == null || url == defaultUrl ? null : url;
    await _storage.write(_chosenKey, _chosen);
  }

  static Future<bool> isReachable(String url) async {
    try {
      final response = await http
          .get(Uri.parse('${apiUrlOf(url)}/legal'))
          .timeout(const Duration(seconds: 5));
      return response.statusCode == 200 &&
          json.decode(response.body) is Map<String, dynamic>;
    } catch (_) {
      return false;
    }
  }

  static String? normalize(String input) {
    final uri = Uri.tryParse(input.trim());
    if (uri == null ||
        !uri.hasAuthority ||
        !uri.isScheme('http') && !uri.isScheme('https')) {
      return null;
    }
    final text = uri.replace(query: null, fragment: null).toString();
    return text.endsWith('/') ? text.substring(0, text.length - 1) : text;
  }
}
