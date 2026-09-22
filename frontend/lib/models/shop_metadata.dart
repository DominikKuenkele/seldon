class ShopMetadata {
  final String id;
  final String name;
  final int version;
  final int updatedAt;
  final int? deletedAt;

  ShopMetadata({
    required this.id,
    required this.name,
    this.version = 0,
    this.updatedAt = 0,
    this.deletedAt,
  });

  factory ShopMetadata.fromJson(Map<String, dynamic> json) {
    return ShopMetadata(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      version: (json['version'] as num?)?.toInt() ?? 0,
      updatedAt: (json['updated_at'] as num?)?.toInt() ?? 0,
      deletedAt: (json['deleted_at'] as num?)?.toInt(),
    );
  }
}
