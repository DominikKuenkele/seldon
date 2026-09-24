import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../constants/app_constants.dart';
import '../models/auth_response.dart';
import '../models/profile.dart';
import 'database.dart';
import 'locale_service.dart';

enum AuthError {
  invalidCredentials,
  userAlreadyExists,
  missingCredentials,
  passwordTooShort,
  invalidLanguage,
  offline,
  unknown,
}

class AuthException implements Exception {
  final AuthError error;
  AuthException(this.error);

  @override
  String toString() => 'AuthException($error)';
}

const _authErrorCodes = {
  'invalid_credentials': AuthError.invalidCredentials,
  'user_already_exists': AuthError.userAlreadyExists,
  'missing_credentials': AuthError.missingCredentials,
  'password_too_short': AuthError.passwordTooShort,
  'invalid_language': AuthError.invalidLanguage,
};

Map<String, String> languageHeader() => {
  'Accept-Language': LocaleService().displayedLanguageTag,
};

class AuthService {
  final String baseUrl;
  final FlutterSecureStorage _storage;

  static const String _sessionKey = 'session_id';
  static const String _accountKey = 'account_email';
  static const String _isDebugKey = 'is_debug';
  static const String _userIdKey = 'user_id';
  static const String _languageKey = 'language';
  static const String _followDevice = '';
  static const String debugModeKey = 'debug_mode_enabled';

  AuthService({
    this.baseUrl = AppConstants.apiBaseUrl,
    FlutterSecureStorage? storage,
  }) : _storage =
           storage ?? const FlutterSecureStorage(aOptions: AndroidOptions());

  Future<String> register(String email, String password) =>
      _authenticate('register', email, password);

  Future<String> login(String email, String password) =>
      _authenticate('login', email, password);

  Future<String> _authenticate(
    String action,
    String email,
    String password,
  ) async {
    final response = await _send(
      () => http.post(
        Uri.parse('$baseUrl/auth/$action'),
        headers: {'Content-Type': 'application/json', ...languageHeader()},
        body: json.encode({'email': email, 'password': password}),
      ),
    );
    final authResponse = AuthResponse.fromJson(json.decode(response.body));
    await _activateAccount(email);
    await _storage.write(key: _sessionKey, value: authResponse.sessionId);
    return authResponse.sessionId;
  }

  /// Throws an [AuthException] carrying the server's error code.
  Future<http.Response> _send(Future<http.Response> Function() request) async {
    final http.Response response;
    try {
      response = await request().timeout(const Duration(seconds: 10));
    } catch (_) {
      throw AuthException(AuthError.offline);
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    }
    String? code;
    try {
      code =
          (json.decode(response.body) as Map<String, dynamic>)['error']
              as String?;
    } catch (_) {}
    throw AuthException(_authErrorCodes[code] ?? AuthError.unknown);
  }

  Future<void> logout() async {
    final sessionId = await getSessionId();
    if (sessionId != null) {
      try {
        await http.post(
          Uri.parse('$baseUrl/auth/logout'),
          headers: {'Content-Type': 'application/json', ...languageHeader()},
          body: json.encode({'session_id': sessionId}),
        );
      } catch (_) {}
    }
    await _clearAccountState();
  }

  Future<String?> getSessionId() async {
    return await _storage.read(key: _sessionKey);
  }

  Future<bool> isLoggedIn() async {
    final sessionId = await getSessionId();
    return sessionId != null && sessionId.isNotEmpty;
  }

  Future<void> clearSession() async {
    await _storage.delete(key: _sessionKey);
  }

  /// Only when the server rejects the session; network failures must keep both.
  Future<void> invalidateSession() async {
    await _clearAccountState();
  }

  /// Cached so the debug toggle and language still apply when starting
  /// offline.
  Future<Profile> fetchProfile() async {
    final sessionId = await getSessionId();
    if (sessionId == null) return Profile();
    try {
      final response = await http
          .get(
            Uri.parse('$baseUrl/auth/me'),
            headers: {'x-session-id': sessionId, ...languageHeader()},
          )
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final body = json.decode(response.body) as Map<String, dynamic>;
        final profile = Profile(
          userId: body['user_id']?.toString(),
          isDebug: body['is_debug'] == true,
          language: body['language'] as String?,
        );
        await _storage.write(
          key: _isDebugKey,
          value: profile.isDebug.toString(),
        );
        await _storage.write(key: _userIdKey, value: profile.userId);
        await _cacheLanguage(profile.language);
        return profile;
      }
    } catch (_) {}
    return Profile(
      userId: await _storage.read(key: _userIdKey),
      isDebug: await _storage.read(key: _isDebugKey) == 'true',
      language: await cachedLanguage(),
    );
  }

  Future<String?> cachedLanguage() async {
    final stored = await _storage.read(key: _languageKey);
    return stored == null || stored == _followDevice ? null : stored;
  }

  Future<void> setLanguage(String? language) async {
    final sessionId = await getSessionId();
    await _send(
      () => http.put(
        Uri.parse('$baseUrl/auth/me/language'),
        headers: {
          'Content-Type': 'application/json',
          'x-session-id': sessionId ?? '',
          ...languageHeader(),
        },
        body: json.encode({'language': language}),
      ),
    );
    await _cacheLanguage(language);
  }

  Future<void> _cacheLanguage(String? language) =>
      _storage.write(key: _languageKey, value: language ?? _followDevice);

  Future<String?> currentUserId() => _storage.read(key: _userIdKey);

  Future<bool> readFlag(String key) async =>
      await _storage.read(key: key) == 'true';

  Future<void> writeFlag(String key, bool value) =>
      _storage.write(key: key, value: value.toString());

  Future<void> _clearAccountState() async {
    await _storage.delete(key: _sessionKey);
    await _storage.delete(key: _accountKey);
    await _storage.delete(key: _isDebugKey);
    await _storage.delete(key: _userIdKey);
    await _storage.delete(key: _languageKey);
    await _storage.delete(key: debugModeKey);
    await DatabaseService().clearAll();
  }

  Future<void> _activateAccount(String email) async {
    final account = email.trim().toLowerCase();
    final previousAccount = await _storage.read(key: _accountKey);
    if (previousAccount != account) {
      await DatabaseService().clearAll();
    }
    await _storage.write(key: _accountKey, value: account);
  }
}
