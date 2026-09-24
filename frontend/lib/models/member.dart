class Member {
  final String userId;
  final String email;

  Member({required this.userId, required this.email});

  factory Member.fromJson(Map<String, dynamic> json) {
    return Member(
      userId: json['user_id'].toString(),
      email: json['email'] as String? ?? '',
    );
  }
}
