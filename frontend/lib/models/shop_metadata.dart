class GeoPoint {
  final double latitude;
  final double longitude;

  const GeoPoint(this.latitude, this.longitude);

  @override
  bool operator ==(Object other) =>
      other is GeoPoint &&
      other.latitude == latitude &&
      other.longitude == longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);
}

class ShopMetadata {
  final String id;
  final String name;
  final int version;
  final int updatedAt;
  final int? deletedAt;

  final int memberCount;
  final GeoPoint? location;

  bool get isShared => memberCount > 1;

  ShopMetadata({
    required this.id,
    required this.name,
    this.version = 0,
    this.updatedAt = 0,
    this.deletedAt,
    this.memberCount = 1,
    this.location,
  });

  factory ShopMetadata.fromJson(Map<String, dynamic> json) {
    return ShopMetadata(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      version: (json['version'] as num?)?.toInt() ?? 0,
      updatedAt: (json['updated_at'] as num?)?.toInt() ?? 0,
      deletedAt: (json['deleted_at'] as num?)?.toInt(),
      memberCount: (json['member_count'] as num?)?.toInt() ?? 1,
    );
  }
}
