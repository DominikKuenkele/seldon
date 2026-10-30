import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../constants/app_version.dart';
import '../models/auth.dart';
import '../models/profile.dart';
import 'app_update.dart';
import 'database.dart';
import 'key_value_store.dart';
import 'passkey_client.dart';
import 'server_config.dart';
import 'locale_service.dart';

enum AuthError {
  invalidCredentials,
  invalidEmail,
  emailTaken,
  passwordTooShort,
  passwordTooLong,
  expired,
  invalidCode,
  notAllowed,
  oidcRejected,
  oidcUnavailable,
  passkeyRejected,
  passkeyUnsupported,
  lastWayIn,
  cancelled,
  rateLimited,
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
  'invalid_email': AuthError.invalidEmail,
  'email_taken': AuthError.emailTaken,
  'password_too_short': AuthError.passwordTooShort,
  'password_too_long': AuthError.passwordTooLong,
  'expired': AuthError.expired,
  'invalid_code': AuthError.invalidCode,
  'not_allowed': AuthError.notAllowed,
  'oidc_rejected': AuthError.oidcRejected,
  'oidc_unavailable': AuthError.oidcUnavailable,
  'passkey_rejected': AuthError.passkeyRejected,
  'last_way_in': AuthError.lastWayIn,
  'invalid_language': AuthError.invalidLanguage,
};

Map<String, String> clientHeaders() => {
  'Accept-Language': LocaleService().displayedLanguageTag,
  'X-Seldon-Client': '${kIsWeb ? 'web' : 'android'}/$appVersion',
};

class AuthService {
  final String? _baseUrl;
  final KeyValueStore _storage;
  final DatabaseService _database;

  static const String _tokenKey = 'session_token';
  static const String _userIdKey = 'user_id';
  static const String _profileKey = 'profile';
  static const String _languageKey = 'language';
  static const String _followDevice = '';
  static const String debugModeKey = 'debug_mode_enabled';

  static final StreamController<void> _sessionChanges =
      StreamController<void>.broadcast();

  static Stream<void> get sessionChanges => _sessionChanges.stream;

  AuthService({
    this._baseUrl,
    KeyValueStore? storage,
    DatabaseService? database,
  }) : _storage = storage ?? const SecureKeyValueStore(),
       _database = database ?? DatabaseService();

  String get baseUrl => _baseUrl ?? ServerConfig.apiUrl;

  Future<void> startGuest() async {
    final body = await _post('/auth/guest', {'device_name': deviceName()});
    await _signedIn(body, mergedGuest: false);
  }

  /// Answers the same for taken emails; the email itself tells the owner.
  Future<String> startRegistration(String email) async {
    final body = await _post('/auth/register', {
      'email': email,
      'device_name': deviceName(),
    }, asGuest: true);
    return body['registration_id'] as String;
  }

  /// Without a password, the account can only use passkeys.
  Future<void> confirmRegistrationEmail(
    String registrationId,
    String code,
    String? password,
  ) async {
    await _post('/auth/register/email', {
      'registration_id': registrationId,
      'code': code,
      'password': ?password,
    });
  }

  Future<AuthenticatorSetup> startRegistrationAuthenticator(
    String registrationId,
  ) async {
    final body = await _post('/auth/register/authenticator', {
      'registration_id': registrationId,
    });
    return AuthenticatorSetup.fromJson(body);
  }

  /// Returns the recovery codes, which are shown only this once.
  Future<List<String>> signUpWithPasskey(String registrationId) async {
    final started = await _post('/auth/register/passkey/start', {
      'registration_id': registrationId,
    });
    final credential = await _createPasskey(started);
    final body = await _post('/auth/register/passkey/finish', {
      'ceremony_id': started['ceremony_id'],
      'credential': credential,
    });
    await _signedIn(body, mergedGuest: false);
    return (body['recovery_codes'] as List).cast<String>();
  }

  /// Returns the recovery codes, which are shown only this once.
  Future<List<String>> confirmRegistration(
    String registrationId,
    String code,
  ) async {
    final body = await _post('/auth/register/confirm', {
      'registration_id': registrationId,
      'code': code,
    });
    await _signedIn(body, mergedGuest: false);
    return (body['recovery_codes'] as List).cast<String>();
  }

  /// Returns the challenge the second factor answers.
  Future<String> login(String email, String password) async {
    final body = await _post('/auth/login', {
      'email': email,
      'password': password,
      'device_name': deviceName(),
    }, asGuest: true);
    return body['challenge_id'] as String;
  }

  Future<void> confirmLogin(String challengeId, String code) async {
    final wasGuest = await _isGuest();
    final body = await _post('/auth/login/confirm', {
      'challenge_id': challengeId,
      'code': code,
    });
    await _signedIn(body, mergedGuest: wasGuest);
  }

  /// Answers the same for unknown emails.
  Future<String> startPasswordReset(String email) async {
    final body = await _post('/auth/password-reset', {'email': email});
    return body['reset_id'] as String;
  }

  Future<void> completePasswordReset({
    required String resetId,
    required String emailCode,
    required String secondFactor,
    String? newPassword,
  }) async {
    final wasGuest = await _isGuest();
    final body = await _post('/auth/password-reset/confirm', {
      'reset_id': resetId,
      'email_code': emailCode,
      'second_factor': secondFactor,
      'new_password': ?newPassword,
      'device_name': deviceName(),
    }, asGuest: true);
    await _signedIn(body, mergedGuest: wasGuest);
  }

  Future<void> signInWithPasskey() async {
    final wasGuest = await _isGuest();
    final started = await _post('/auth/passkey/login/start', {
      'device_name': deviceName(),
    }, asGuest: true);
    final credential = await _usePasskey(started);
    final body = await _post('/auth/passkey/login/finish', {
      'ceremony_id': started['ceremony_id'],
      'credential': credential,
    });
    await _signedIn(body, mergedGuest: wasGuest);
  }

  Future<void> confirmLoginWithPasskey(String challengeId) async {
    final wasGuest = await _isGuest();
    final started = await _post('/auth/login/passkey/start', {
      'challenge_id': challengeId,
    });
    final credential = await _usePasskey(started);
    final body = await _post('/auth/login/passkey/finish', {
      'ceremony_id': started['ceremony_id'],
      'credential': credential,
    });
    await _signedIn(body, mergedGuest: wasGuest);
  }

  Future<AccountSecurity> security() async {
    final response = await _send(
      () async => http.get(
        Uri.parse('$baseUrl/auth/me/security'),
        headers: await authHeaders(),
      ),
    );
    return AccountSecurity.fromJson(
      json.decode(response.body) as Map<String, dynamic>,
    );
  }

  Map<String, dynamic> passwordProof(String password, String code) => {
    'password': password,
    'code': code,
  };

  Future<Map<String, dynamic>> passkeyProof() async {
    final started = await _post(
      '/auth/me/reauthenticate',
      {},
      authenticated: true,
    );
    return {
      'ceremony_id': started['ceremony_id'],
      'credential': await _usePasskey(started),
    };
  }

  Future<void> addPasskey(Map<String, dynamic> proof, String name) async {
    final started = await _post('/auth/me/passkeys/start', {
      'proof': proof,
      'name': name,
    }, authenticated: true);
    await _post('/auth/me/passkeys/finish', {
      'ceremony_id': started['ceremony_id'],
      'credential': await _createPasskey(started),
    }, authenticated: true);
  }

  Future<void> deletePasskey(String id, Map<String, dynamic> proof) => _post(
    '/auth/me/passkeys/$id/remove',
    {'proof': proof},
    authenticated: true,
  );

  Future<Map<String, dynamic>> _createPasskey(
    Map<String, dynamic> started,
  ) async {
    final options = started['options'] as Map<String, dynamic>;
    try {
      return await PasskeyClient().create(
        options['publicKey'] as Map<String, dynamic>,
      );
    } on PasskeyException catch (error) {
      throw AuthException(_passkeyError(error.failure));
    }
  }

  Future<Map<String, dynamic>> _usePasskey(Map<String, dynamic> started) async {
    final options = started['options'] as Map<String, dynamic>;
    try {
      return await PasskeyClient().get(
        options['publicKey'] as Map<String, dynamic>,
      );
    } on PasskeyException catch (error) {
      throw AuthException(_passkeyError(error.failure));
    }
  }

  static AuthError _passkeyError(PasskeyFailure failure) => switch (failure) {
    PasskeyFailure.cancelled => AuthError.cancelled,
    PasskeyFailure.unsupported => AuthError.passkeyUnsupported,
    PasskeyFailure.rejected => AuthError.passkeyRejected,
  };

  Future<List<OidcProviderInfo>> oidcProviders() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/auth/oidc/providers'))
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return [];
      return (json.decode(response.body) as List)
          .map((row) => OidcProviderInfo.fromJson(row as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> completeOidcLogin({
    required String providerId,
    required String code,
    required String codeVerifier,
    required String redirectUri,
  }) async {
    final wasGuest = await _isGuest();
    final body = await _post('/auth/oidc/session', {
      'provider': providerId,
      'code': code,
      'code_verifier': codeVerifier,
      'redirect_uri': redirectUri,
      'device_name': deviceName(),
    }, asGuest: true);
    await _signedIn(body, mergedGuest: wasGuest);
  }

  Future<void> logout() async {
    try {
      await http
          .post(Uri.parse('$baseUrl/auth/logout'), headers: await authHeaders())
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
    await _clearAccountState();
  }

  Future<List<DeviceSession>> sessions() async {
    final response = await _send(
      () async => http.get(
        Uri.parse('$baseUrl/auth/me/sessions'),
        headers: await authHeaders(),
      ),
    );
    return (json.decode(response.body) as List)
        .map((row) => DeviceSession.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  Future<void> revokeSession(String sessionId) async {
    await _send(
      () async => http.delete(
        Uri.parse('$baseUrl/auth/me/sessions/$sessionId'),
        headers: await authHeaders(),
      ),
    );
  }

  Future<void> setPassword(Map<String, dynamic> proof, String newPassword) =>
      _post('/auth/me/password', {
        'proof': proof,
        'new_password': newPassword,
      }, authenticated: true);

  Future<void> removePassword(Map<String, dynamic> proof) =>
      _post('/auth/me/password/remove', {'proof': proof}, authenticated: true);

  Future<AuthenticatorSetup> startAuthenticatorSetup(
    Map<String, dynamic> proof,
  ) async {
    final body = await _post('/auth/me/authenticator', {
      'proof': proof,
    }, authenticated: true);
    return AuthenticatorSetup.fromJson(body);
  }

  Future<List<String>> confirmAuthenticatorSetup(String code) async {
    final body = await _post('/auth/me/authenticator/confirm', {
      'code': code,
    }, authenticated: true);
    return (body['recovery_codes'] as List).cast<String>();
  }

  Future<void> removeAuthenticator(Map<String, dynamic> proof) => _post(
    '/auth/me/authenticator/remove',
    {'proof': proof},
    authenticated: true,
  );

  Future<String> startEmailChange(
    Map<String, dynamic> proof,
    String email,
  ) async {
    final body = await _post('/auth/me/email', {
      'proof': proof,
      'email': email,
    }, authenticated: true);
    return body['change_id'] as String;
  }

  Future<void> confirmEmailChange(String changeId, String code) async {
    await _post('/auth/me/email/confirm', {
      'change_id': changeId,
      'code': code,
    }, authenticated: true);
    await fetchProfile();
  }

  /// Only direct accounts send a [proof]; the others confirm in the app instead.
  Future<void> deleteAccount(Map<String, dynamic>? proof) async {
    await _post('/auth/me/delete', {'proof': proof}, authenticated: true);
    await _clearAccountState();
  }

  Future<String?> sessionToken() => _storage.read(_tokenKey);

  /// Nobody has to sign up first: without a session the device becomes a guest.
  /// Offline that fails, and the next sync tries again.
  Future<String?> ensureSession() async {
    final token = await sessionToken();
    if (token != null) return token;
    if (await needsSignInAgain()) return null;
    try {
      await startGuest();
    } on AuthException {
      return null;
    }
    return sessionToken();
  }

  Future<Map<String, String>> authHeaders() async {
    final token = await sessionToken();
    return {
      ...clientHeaders(),
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  Future<bool> isLoggedIn() async {
    final token = await sessionToken();
    return token != null && token.isNotEmpty;
  }

  /// Only when the server rejects the session; network failures must keep it.
  /// An account keeps its unsynced changes for its owner; a guest can't return.
  Future<void> invalidateSession() async {
    if ((await cachedProfile()).isGuest) return _clearAccountState();
    await _storage.delete(_tokenKey);
    _sessionChanges.add(null);
  }

  Future<bool> needsSignInAgain() async =>
      !await isLoggedIn() &&
      await currentUserId() != null &&
      !(await cachedProfile()).isGuest;

  Future<void> discardSignedOutAccount() => _clearAccountState();

  /// Cached so the account, debug toggle and language still apply offline.
  Future<Profile> fetchProfile() async {
    if (!await isLoggedIn()) return Profile();
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/auth/me'), headers: await authHeaders())
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final profile = Profile.fromJson(
          json.decode(response.body) as Map<String, dynamic>,
        );
        await _storage.write(_profileKey, json.encode(profile.toJson()));
        await _storage.write(_userIdKey, profile.userId);
        await _cacheLanguage(profile.language);
        return profile;
      }
    } catch (_) {}
    return cachedProfile();
  }

  Future<Profile> cachedProfile() async {
    final cached = await _storage.read(_profileKey);
    if (cached == null) return Profile(userId: await currentUserId());
    return Profile.fromJson(json.decode(cached) as Map<String, dynamic>);
  }

  Future<String?> cachedLanguage() async {
    final stored = await _storage.read(_languageKey);
    return stored == null || stored == _followDevice ? null : stored;
  }

  Future<void> setLanguage(String? language) async {
    await _post(
      '/auth/me/language',
      {'language': language},
      authenticated: true,
      method: 'PUT',
    );
    await _cacheLanguage(language);
  }

  Future<void> _cacheLanguage(String? language) =>
      _storage.write(_languageKey, language ?? _followDevice);

  Future<String?> currentUserId() => _storage.read(_userIdKey);

  Future<bool> readFlag(String key) async => await _storage.read(key) == 'true';

  Future<void> writeFlag(String key, bool value) =>
      _storage.write(key, value.toString());

  static String deviceName() {
    if (kIsWeb) return 'Web';
    final platform = defaultTargetPlatform.name;
    return platform[0].toUpperCase() + platform.substring(1);
  }

  Future<bool> _isGuest() async =>
      await isLoggedIn() && (await cachedProfile()).isGuest;

  /// A guest's session travels along, so signing up or in keeps their data.
  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> payload, {
    bool asGuest = false,
    bool authenticated = false,
    String method = 'POST',
  }) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      ...clientHeaders(),
      if (authenticated || (asGuest && await _isGuest()))
        ...await authHeaders(),
    };
    final uri = Uri.parse('$baseUrl$path');
    final body = json.encode(payload);
    final response = await _send(
      () => method == 'PUT'
          ? http.put(uri, headers: headers, body: body)
          : http.post(uri, headers: headers, body: body),
    );
    if (response.body.isEmpty) return {};
    return json.decode(response.body) as Map<String, dynamic>;
  }

  /// Throws an [AuthException] carrying the server's error code.
  Future<http.Response> _send(Future<http.Response> Function() request) async {
    final http.Response response;
    try {
      response = await request().timeout(const Duration(seconds: 15));
    } catch (_) {
      throw AuthException(AuthError.offline);
    }
    AppUpdateService().observe(response);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    }
    if (response.statusCode == 429) throw AuthException(AuthError.rateLimited);
    String? code;
    try {
      code =
          (json.decode(response.body) as Map<String, dynamic>)['error']
              as String?;
    } catch (_) {}
    throw AuthException(_authErrorCodes[code] ?? AuthError.unknown);
  }

  Future<void> _signedIn(
    Map<String, dynamic> body, {
    required bool mergedGuest,
  }) async {
    final userId = body['user_id'] as String;
    final previousUserId = await currentUserId();
    if (previousUserId != null && previousUserId != userId) {
      if (mergedGuest) {
        await _database.resetReplica();
      } else {
        await _database.clearAll();
      }
    }
    await _storage.write(_tokenKey, body['token'] as String);
    await _storage.write(_userIdKey, userId);
    await _storage.delete(_profileKey);
    _sessionChanges.add(null);
    await fetchProfile();
  }

  Future<void> _clearAccountState() async {
    for (final key in [
      _tokenKey,
      _userIdKey,
      _profileKey,
      _languageKey,
      debugModeKey,
    ]) {
      await _storage.delete(key);
    }
    _sessionChanges.add(null);
    await _database.clearAll();
  }
}
