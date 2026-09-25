enum AccountKind { guest, direct, oidc }

class Profile {
  final String? userId;
  final AccountKind kind;
  final String? email;
  final bool emailVerified;
  final bool isDebug;

  /// `null` follows the device's language.
  final String? language;

  Profile({
    this.userId,
    this.kind = AccountKind.guest,
    this.email,
    this.emailVerified = false,
    this.isDebug = false,
    this.language,
  });

  bool get isGuest => kind == AccountKind.guest;

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
    userId: json['user_id']?.toString(),
    kind: AccountKind.values.firstWhere(
      (kind) => kind.name == json['kind'],
      orElse: () => AccountKind.guest,
    ),
    email: json['email'] as String?,
    emailVerified: json['email_verified'] == true,
    isDebug: json['is_debug'] == true,
    language: json['language'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'kind': kind.name,
    'email': email,
    'email_verified': emailVerified,
    'is_debug': isDebug,
    'language': language,
  };
}
