class AuthenticatorSetup {
  final String registrationId;
  final String secret;
  final String otpauthUrl;

  AuthenticatorSetup({
    required this.registrationId,
    required this.secret,
    required this.otpauthUrl,
  });

  factory AuthenticatorSetup.fromJson(Map<String, dynamic> json) =>
      AuthenticatorSetup(
        registrationId: json['registration_id'] as String? ?? '',
        secret: json['secret'] as String,
        otpauthUrl: json['otpauth_url'] as String,
      );
}

class DeviceSession {
  final String id;
  final String deviceName;
  final DateTime lastUsedAt;
  final bool current;

  DeviceSession({
    required this.id,
    required this.deviceName,
    required this.lastUsedAt,
    required this.current,
  });

  factory DeviceSession.fromJson(Map<String, dynamic> json) => DeviceSession(
    id: json['id'] as String,
    deviceName: json['device_name'] as String,
    lastUsedAt: DateTime.fromMillisecondsSinceEpoch(
      json['last_used_at_ms'] as int,
    ),
    current: json['current'] == true,
  );
}

class OidcProviderInfo {
  final String id;
  final String displayName;
  final String authorizationEndpoint;
  final String clientId;
  final List<String> scopes;
  final bool listed;

  OidcProviderInfo({
    required this.id,
    required this.displayName,
    required this.authorizationEndpoint,
    required this.clientId,
    required this.scopes,
    this.listed = true,
  });

  factory OidcProviderInfo.fromJson(Map<String, dynamic> json) =>
      OidcProviderInfo(
        id: json['id'] as String,
        displayName: json['display_name'] as String,
        authorizationEndpoint: json['authorization_endpoint'] as String,
        clientId: json['client_id'] as String,
        scopes: (json['scopes'] as List).cast<String>(),
        listed: json['listed'] as bool? ?? true,
      );
}

class PasskeyInfo {
  final String id;
  final String name;
  final DateTime? lastUsedAt;

  PasskeyInfo({required this.id, required this.name, this.lastUsedAt});

  factory PasskeyInfo.fromJson(Map<String, dynamic> json) => PasskeyInfo(
    id: json['id'] as String,
    name: json['name'] as String,
    lastUsedAt: json['last_used_at_ms'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(json['last_used_at_ms'] as int),
  );
}

class AccountSecurity {
  final bool hasPassword;
  final bool hasAuthenticator;
  final List<PasskeyInfo> passkeys;

  AccountSecurity({
    required this.hasPassword,
    required this.hasAuthenticator,
    required this.passkeys,
  });

  factory AccountSecurity.fromJson(Map<String, dynamic> json) =>
      AccountSecurity(
        hasPassword: json['has_password'] == true,
        hasAuthenticator: json['has_authenticator'] == true,
        passkeys: (json['passkeys'] as List)
            .map((row) => PasskeyInfo.fromJson(row as Map<String, dynamic>))
            .toList(),
      );

  bool get canRemovePassword =>
      _canSignIn(password: false, authenticator: hasAuthenticator);

  bool get canRemoveAuthenticator =>
      _canSignIn(password: hasPassword, authenticator: false);

  bool get canRemovePasskey => _canSignIn(
    password: hasPassword,
    authenticator: hasAuthenticator,
    passkeys: passkeys.length - 1,
  );

  // The server's rule (`WaysIn::can_sign_in`), so the app can refuse before
  // asking for a proof; the server still checks.
  bool _canSignIn({
    required bool password,
    required bool authenticator,
    int? passkeys,
  }) => (passkeys ?? this.passkeys.length) > 0 || (password && authenticator);
}
