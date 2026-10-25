import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import '../models/auth.dart';
import 'auth_service.dart';

// Debug builds and the test app install as separate apps (`applicationIdSuffix` in
// build.gradle.kts).
const _testApp = bool.fromEnvironment('TEST_APP');
const _callbackScheme = kDebugMode
    ? 'de.dominikkuenkele.seldon.dev'
    : _testApp
    ? 'de.dominikkuenkele.seldon.test'
    : 'de.dominikkuenkele.seldon';

/// The app runs the provider's login page itself (public client with PKCE) and
/// only hands the resulting code to the backend, which redeems it.
Future<void> signInWithOidc(
  OidcProviderInfo provider, {
  AuthService? auth,
}) async {
  final codeVerifier = _randomToken(48);
  final state = _randomToken(24);
  final redirectUri = kIsWeb
      ? '${Uri.base.origin}/auth.html'
      : '$_callbackScheme://auth';
  final authorization = Uri.parse(provider.authorizationEndpoint).replace(
    queryParameters: {
      'response_type': 'code',
      'client_id': provider.clientId,
      'redirect_uri': redirectUri,
      'scope': provider.scopes.join(' '),
      'state': state,
      'code_challenge': _codeChallenge(codeVerifier),
      'code_challenge_method': 'S256',
    },
  );

  final String callback;
  try {
    callback = await FlutterWebAuth2.authenticate(
      url: authorization.toString(),
      callbackUrlScheme: _callbackScheme,
    );
  } on PlatformException catch (error) {
    throw AuthException(
      error.code == 'CANCELED' ? AuthError.cancelled : AuthError.unknown,
    );
  }

  final returned = Uri.parse(callback).queryParameters;
  final code = returned['code'];
  if (returned['state'] != state || code == null) {
    throw AuthException(AuthError.oidcRejected);
  }
  await (auth ?? AuthService()).completeOidcLogin(
    providerId: provider.id,
    code: code,
    codeVerifier: codeVerifier,
    redirectUri: redirectUri,
  );
}

String _randomToken(int bytes) {
  final random = Random.secure();
  return base64UrlEncode(List<int>.generate(bytes, (_) => random.nextInt(256)))
      .replaceAll('=', '');
}

String _codeChallenge(String verifier) =>
    base64UrlEncode(sha256.convert(utf8.encode(verifier)).bytes)
        .replaceAll('=', '');
