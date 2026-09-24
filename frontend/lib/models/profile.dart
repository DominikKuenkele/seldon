class Profile {
  final String? userId;
  final bool isDebug;

  /// `null` follows the device's language.
  final String? language;

  Profile({this.userId, this.isDebug = false, this.language});
}
