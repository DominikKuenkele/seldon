import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../constants/app_constants.dart';
import '../models/basket.dart';
import '../models/basket_metadata.dart';
import '../models/debug_info.dart';
import '../models/item.dart';
import '../models/member.dart';
import '../models/shop_metadata.dart';
import 'auth_service.dart';
import 'device_id_service.dart';
import 'local_command_repository.dart';
import 'replica_repository.dart';
import 'sync_service.dart';

class ApiService {
  final String baseUrl;
  final AuthService _authService;
  final SyncService _syncService;
  final ReplicaRepository _replica;
  final LocalCommandRepository _commands;
  final DeviceIdService _deviceId;
  static const _requestTimeout = Duration(seconds: 3);

  ApiService({this.baseUrl = AppConstants.apiBaseUrl})
    : _authService = AuthService(),
      _syncService = SyncService(),
      _replica = ReplicaRepository(),
      _commands = LocalCommandRepository(),
      _deviceId = DeviceIdService();

  Future<Map<String, String>> _getHeaders([
    Map<String, String>? additionalHeaders,
  ]) async {
    final headers = <String, String>{...?additionalHeaders};
    final sessionId = await _authService.getSessionId();
    if (sessionId != null) {
      headers['x-session-id'] = sessionId;
    }
    return headers;
  }

  void _checkAuthError(http.Response response) {
    if (response.statusCode == 401) {
      throw UnauthorizedException('Session expired or invalid');
    }
  }

  // Items API (online-only — search and item management require the server)
  Future<List<Item>> searchItems(String query, String basketId) async {
    try {
      final uri = Uri.parse('$baseUrl/items/search')
          .replace(queryParameters: {'q': query, 'basket_id': basketId});
      final response = await http
          .get(uri, headers: await _getHeaders())
          .timeout(const Duration(seconds: 10));
      _checkAuthError(response);
      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        debugPrint(
          '[ApiService] searchItems: ${data.length} results for "$query"',
        );
        return data.map((item) => Item.fromJson(item)).toList();
      }
      debugPrint(
        '[ApiService] searchItems: status ${response.statusCode} for "$query"',
      );
      return [];
    } catch (e) {
      debugPrint('[ApiService] searchItems error: $e');
      if (e is UnauthorizedException) rethrow;
      return [];
    }
  }

  Future<void> deleteItem(String itemId) async {
    try {
      final response = await http
          .delete(
            Uri.parse('$baseUrl/items/$itemId'),
            headers: await _getHeaders(),
          )
          .timeout(_requestTimeout);
      _checkAuthError(response);
    } catch (_) {}
  }

  // ── Sharing (online-only) ─────────────────────────────────────────────────
  // [collection] is 'baskets' or 'shops'.

  Future<List<Member>> listMembers(String collection, String id) async {
    final response = await _sharingRequest(
      () async => http.get(
        Uri.parse('$baseUrl/$collection/$id/members'),
        headers: await _getHeaders(),
      ),
    );
    final List<dynamic> data = json.decode(response.body);
    return data
        .map((row) => Member.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  Future<void> addMember(String collection, String id, String email) async {
    await _sharingRequest(
      () async => http.post(
        Uri.parse('$baseUrl/$collection/$id/members'),
        headers: await _getHeaders({'Content-Type': 'application/json'}),
        body: json.encode({'email': email.trim()}),
      ),
    );
  }

  Future<void> removeMember(String collection, String id, String userId) async {
    await _sharingRequest(
      () async => http.delete(
        Uri.parse('$baseUrl/$collection/$id/members/$userId'),
        headers: await _getHeaders(),
      ),
    );
  }

  /// Runs a sharing request, turning failures into a [SharingException]
  /// with a message fit for the user.
  Future<http.Response> _sharingRequest(
    Future<http.Response> Function() send,
  ) async {
    final http.Response response;
    try {
      response = await send().timeout(const Duration(seconds: 10));
    } catch (_) {
      throw SharingException('Sharing needs a connection to the server');
    }
    _checkAuthError(response);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    }
    if (response.statusCode == 404 &&
        response.body.contains('user_not_found')) {
      throw SharingException('No account with that email');
    }
    if (response.statusCode == 404) {
      throw SharingException('Not found, or no longer shared with you');
    }
    throw SharingException('Something went wrong (${response.statusCode})');
  }

  // ── Debug (online-only, debug users only — 404 for everyone else) ───────

  Future<ShopGraph> getShopGraph(String shopId) async {
    final response = await http
        .get(
          Uri.parse('$baseUrl/debug/shops/$shopId/graph'),
          headers: await _getHeaders(),
        )
        .timeout(const Duration(seconds: 10));
    _checkAuthError(response);
    if (response.statusCode != 200) {
      throw Exception('status ${response.statusCode}');
    }
    return ShopGraph.fromJson(json.decode(response.body));
  }

  Future<List<Consumption>> getBasketConsumptions(String basketId) async {
    final response = await http
        .get(
          Uri.parse('$baseUrl/debug/baskets/$basketId/consumptions'),
          headers: await _getHeaders(),
        )
        .timeout(const Duration(seconds: 10));
    _checkAuthError(response);
    if (response.statusCode != 200) {
      throw Exception('status ${response.statusCode}');
    }
    final List<dynamic> data = json.decode(response.body);
    return data
        .map((row) => Consumption.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  /// The shop's learned order as currently synced locally (no network).
  Future<List<String>> shopItemOrder(String shopId) =>
      _replica.shopItemOrder(shopId);

  // ── Baskets (replica-first reads, outbox-queued writes) ───────────────────

  /// Always reads from the local SQLite replica. Instant, no network.
  Future<List<BasketMetadata>> listBaskets() => _replica.listBaskets();

  /// Reads from the local SQLite replica. When [shopId] is given, items are
  /// re-sorted client-side to match that shop's learned purchase order
  /// (`ordered_item_ids`, already synced locally alongside every other
  /// change) — see `ReplicaRepository.applyShopOrder`.
  /// `null` if the basket doesn't exist (anymore), e.g. deleted by another
  /// member.
  Future<Basket?> getBasket(String id, {String? shopId}) =>
      _replica.getBasket(id, shopId: shopId);

  Future<String> createBasket(String name) async {
    final deviceId = await _deviceId.getDeviceId();
    final basketId = await _commands.createBasket(name, deviceId: deviceId);
    _syncService.sync();
    return basketId;
  }

  Future<void> deleteBasket(String basketId) async {
    final deviceId = await _deviceId.getDeviceId();
    await _commands.deleteBasket(basketId: basketId, deviceId: deviceId);
    _syncService.sync();
  }

  Future<void> addItemToBasket(String basketId, String itemName) async {
    final deviceId = await _deviceId.getDeviceId();
    await _commands.addBasketItem(
      basketId: basketId,
      name: itemName,
      deviceId: deviceId,
    );
    _syncService.sync();
  }

  Future<void> removeItemFromBasket(String basketId, String itemId) async {
    final deviceId = await _deviceId.getDeviceId();
    await _commands.removeBasketItem(
      basketId: basketId,
      basketItemId: itemId,
      deviceId: deviceId,
    );
    _syncService.sync();
  }

  Future<void> consumeItem(
    String basketId,
    String itemId,
    String shopId,
  ) async {
    final deviceId = await _deviceId.getDeviceId();
    await _commands.consumeBasketItem(
      basketId: basketId,
      basketItemId: itemId,
      shopId: shopId,
      deviceId: deviceId,
    );
    _syncService.sync();
  }

  // ── Shops (replica-first reads, outbox-queued writes) ─────────────────────

  Future<List<ShopMetadata>> listShops() => _replica.listShops();

  Future<String> createShop(String name) async {
    final deviceId = await _deviceId.getDeviceId();
    final shopId = await _commands.createShop(name, deviceId: deviceId);
    _syncService.sync();
    return shopId;
  }

  Future<void> deleteShop(String shopId) async {
    final deviceId = await _deviceId.getDeviceId();
    await _commands.deleteShop(shopId: shopId, deviceId: deviceId);
    _syncService.sync();
  }
}

class SharingException implements Exception {
  final String message;
  SharingException(this.message);

  @override
  String toString() => message;
}

class UnauthorizedException implements Exception {
  final String message;
  UnauthorizedException(this.message);

  @override
  String toString() => message;
}
