import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'key_value_store.dart';
import 'server_config.dart';

/// The operator's imprint and privacy pages by language. The server's own pages are
/// cached as Markdown, so they can be read offline too.
class LegalService extends ChangeNotifier {
  static final LegalService _instance = LegalService._internal();
  factory LegalService() => _instance;
  LegalService._internal();

  static const String _cacheKey = 'legal_urls';
  static const String _noticeSeenKey = 'privacy_notice_seen';
  static const String _documentsKey = 'legal_documents';

  final KeyValueStore _storage = const SecureKeyValueStore();

  Map<String, String> imprintUrls = {};
  Map<String, String> privacyUrls = {};
  bool privacyNoticeSeen = false;
  Map<String, String> _documents = {};

  Future<void> loadCached() async {
    privacyNoticeSeen = await _storage.read(_noticeSeenKey) == 'true';
    final documents = await _storage.read(_documentsKey);
    if (documents != null) {
      _documents = (json.decode(documents) as Map<String, dynamic>)
          .cast<String, String>();
    }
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
      return;
    }
    for (final url in [...imprintUrls.values, ...privacyUrls.values]) {
      if (isOwnLegalPage(url)) await _fetchDocument(url);
    }
  }

  /// The cached copy right away, refreshed in the background; `refresh` already
  /// fetched it at start, so it's rarely stale.
  Future<String?> document(String path) async {
    final cached = _documents[path];
    if (cached == null) return _fetchDocument(path);
    unawaited(_fetchDocument(path));
    return cached;
  }

  Future<String?> _fetchDocument(String path) async {
    try {
      final response = await http
          .get(legalPageUri(path), headers: {'Accept': 'text/markdown'})
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return null;
      _documents[path] = response.body;
      await _storage.write(_documentsKey, json.encode(_documents));
      return response.body;
    } catch (_) {
      return null;
    }
  }

  /// Another server has another operator, with their own pages.
  Future<void> forget() async {
    imprintUrls = {};
    privacyUrls = {};
    privacyNoticeSeen = false;
    _documents = {};
    await _storage.delete(_cacheKey);
    await _storage.delete(_documentsKey);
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

/// Paths are the server's own generated pages; full URLs are the operator's own.
bool isOwnLegalPage(String url) => url.startsWith('/');

Uri legalPageUri(String url, {String? serverUrl}) => Uri.parse(
  isOwnLegalPage(url) ? '${serverUrl ?? ServerConfig.url}$url' : url,
);
