class AuthResponse {
  final String sessionId;

  AuthResponse({required this.sessionId});

  factory AuthResponse.fromJson(Map<String, dynamic> json) {
    return AuthResponse(sessionId: json['session_id'] as String);
  }

  Map<String, dynamic> toJson() {
    return {'session_id': sessionId};
  }
}
