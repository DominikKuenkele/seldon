import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Provides a stable per-install device identifier, used to tag every
/// outgoing sync command (`CommandEnvelope.device_id`). Generated once and
/// persisted in secure storage.
class DeviceIdService {
  DeviceIdService({FlutterSecureStorage? storage})
    : _storage =
          storage ?? const FlutterSecureStorage(aOptions: AndroidOptions());

  static const _deviceIdKey = 'device_id';

  final FlutterSecureStorage _storage;
  String? _cached;

  Future<String> getDeviceId() async {
    final cached = _cached;
    if (cached != null) return cached;

    final stored = await _storage.read(key: _deviceIdKey);
    if (stored != null && stored.isNotEmpty) {
      _cached = stored;
      return stored;
    }

    final generated = _uuid();
    await _storage.write(key: _deviceIdKey, value: generated);
    _cached = generated;
    return generated;
  }

  String _uuid() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}
