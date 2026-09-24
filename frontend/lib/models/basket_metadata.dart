class BasketMetadata {
  final String id;
  final String name;
  final int version;
  final int updatedAt;
  final int? deletedAt;

  /// How many users it's shared with (1 = only you).
  final int memberCount;

  bool get isShared => memberCount > 1;

  BasketMetadata({
    required this.id,
    required this.name,
    this.version = 0,
    this.updatedAt = 0,
    this.deletedAt,
    this.memberCount = 1,
  });

  factory BasketMetadata.fromJson(Map<String, dynamic> json) {
    return BasketMetadata(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      version: (json['version'] as num?)?.toInt() ?? 0,
      updatedAt: (json['updated_at'] as num?)?.toInt() ?? 0,
      deletedAt: (json['deleted_at'] as num?)?.toInt(),
      memberCount: (json['member_count'] as num?)?.toInt() ?? 1,
    );
  }
}
