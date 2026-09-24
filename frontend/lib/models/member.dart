/// Someone a basket or shop is shared with. Every member has full rights.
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
