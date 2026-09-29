import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'passkey_client_web.dart'
    if (dart.library.io) 'passkey_client_native.dart'
    as platform;

enum PasskeyFailure { cancelled, unsupported, rejected }

class PasskeyException implements Exception {
  const PasskeyException(this.failure);

  final PasskeyFailure failure;
}

/// WebAuthn through the platform: the browser on web, Credential Manager on
/// Android. Takes the server's `publicKey` options and returns the credential
/// as JSON for the server to verify.
class PasskeyClient {
  static const _channel = MethodChannel('shopping/passkeys');

  Future<Map<String, dynamic>> create(Map<String, dynamic> publicKey) =>
      _call('create', publicKey);

  Future<Map<String, dynamic>> get(Map<String, dynamic> publicKey) =>
      _call('get', publicKey);

  Future<Map<String, dynamic>> _call(
    String method,
    Map<String, dynamic> publicKey,
  ) async {
    final options = jsonEncode(_withoutNulls(publicKey));
    final String answer;
    if (kIsWeb) {
      answer = await platform.callBrowser(method, options);
    } else if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        answer = (await _channel.invokeMethod<String>(method, options))!;
      } on PlatformException catch (error) {
        throw PasskeyException(_failure(error.code));
      }
    } else {
      throw const PasskeyException(PasskeyFailure.unsupported);
    }
    final credential = jsonDecode(answer) as Map<String, dynamic>;
    if (credential['error'] case final String code) {
      throw PasskeyException(_failure(code));
    }
    return credential;
  }
}

PasskeyFailure _failure(String code) => PasskeyFailure.values.firstWhere(
  (failure) => failure.name == code,
  orElse: () => PasskeyFailure.rejected,
);

/// Credential Manager rejects explicit nulls where WebAuthn allows a field to be
/// left out.
Object? _withoutNulls(Object? value) => switch (value) {
  Map() => {
    for (final entry in value.entries)
      if (entry.value != null) entry.key: _withoutNulls(entry.value),
  },
  List() => [for (final item in value) _withoutNulls(item)],
  _ => value,
};
