import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'key_value_store.dart';
import 'server_config.dart';

/// The operator's imprint and privacy pages by language, cached so they're listed
/// offline too.
class LegalService extends ChangeNotifier {
  static final LegalService _instance = LegalService._internal();
  factory LegalService() => _instance;
  LegalService._internal();

  static const String _cacheKey = 'legal_urls';
  static const String _noticeSeenKey = 'privacy_notice_seen';

  final KeyValueStore _storage = const SecureKeyValueStore();

  Map<String, String> imprintUrls = {};
  Map<String, String> privacyUrls = {};
  bool privacyNoticeSeen = false;

  Future<void> loadCached() async {
    privacyNoticeSeen = await _storage.read(_noticeSeenKey) == 'true';
    final cached = await _storage.read(_cacheKey);
    if (cached == null) return;
    _apply(json.decode(cached) as Map<String, dynamic>);
    notifyListeners();
  }

  Future<void> refresh() async {
    try {
      final response = await http
          .get(Uri.parse('${ServerConfig.url}/legal'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return;
      _apply(json.decode(response.body) as Map<String, dynamic>);
      await _storage.write(_cacheKey, response.body);
      notifyListeners();
    } catch (_) {
      // Offline: the cached links stay.
    }
  }

  /// Another server has another operator, with their own pages.
  Future<void> forget() async {
    imprintUrls = {};
    privacyUrls = {};
    privacyNoticeSeen = false;
    await _storage.delete(_cacheKey);
    await _storage.delete(_noticeSeenKey);
    notifyListeners();
  }

  Future<void> markPrivacyNoticeSeen() async {
    privacyNoticeSeen = true;
    await _storage.write(_noticeSeenKey, 'true');
  }

  void _apply(Map<String, dynamic> body) {
    imprintUrls = _urls(body['imprint_urls']);
    privacyUrls = _urls(body['privacy_urls']);
  }

  static Map<String, String> _urls(Object? byLanguage) =>
      (byLanguage as Map<String, dynamic>? ?? {}).cast<String, String>();
}

String? pickLegalUrl(Map<String, String> urls, String language) =>
    urls[language] ?? urls['en'] ?? urls.values.firstOrNull;
