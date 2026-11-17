import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/basket.dart';
import '../models/basket_metadata.dart';
import '../models/debug_info.dart';
import '../models/item.dart';
import '../models/member.dart';
import '../models/recommendation.dart';
import '../models/removed_item.dart';
import '../models/shop_metadata.dart';
import 'auth_service.dart';
import 'device_id_service.dart';
import 'local_command_repository.dart';
import 'recommendation_store.dart';
import 'replica_repository.dart';
import 'server_config.dart';
import 'sync_service.dart';

class ApiService {
  final String? _baseUrl;
  final AuthService _authService;
  final SyncService _syncService;
  final ReplicaRepository _replica;
  final LocalCommandRepository _commands;
  final DeviceIdService _deviceId;
  final RecommendationStore _recommendations;
  static const _requestTimeout = Duration(seconds: 3);

  ApiService({this._baseUrl})
    : _authService = AuthService(),
      _syncService = SyncService(),
      _replica = ReplicaRepository(),
      _commands = LocalCommandRepository(),
      _deviceId = DeviceIdService(),
      _recommendations = RecommendationStore();

  String get baseUrl => _baseUrl ?? ServerConfig.apiUrl;

  Future<Map<String, String>> _getHeaders([
    Map<String, String>? additionalHeaders,
  ]) async {
    return {...await _authService.authHeaders(), ...?additionalHeaders};
  }

  void _checkAuthError(http.Response response) {
    if (response.statusCode == 401) {
      throw UnauthorizedException('Session expired or invalid');
    }
  }

  Future<List<Item>> searchItems(String query, String basketId) async {
    // A 401 without a session would clear the guest's local lists.
    if (!await _authService.isLoggedIn()) return [];
    try {
      final uri = Uri.parse('$baseUrl/items/search')
          .replace(queryParameters: {'q': query, 'basket_id': basketId});
      final response = await http
          .get(uri, headers: await _getHeaders())
          .timeout(const Duration(seconds: 10));
      _checkAuthError(response);
      if (response.statusCode == 200) {
        final data = json.decode(response.body) as List<dynamic>;
        return data
            .map((item) => Item.fromJson(item as Map<String, dynamic>))
            .toList();
      }
      return [];
    } catch (e) {
      debugPrint('[ApiService] searchItems error: $e');
      if (e is UnauthorizedException) rethrow;
      return [];
    }
  }

  /// Online; the answer is cached, so recommendations work offline from the last one.
  Future<void> refreshBasketStats(String basketId) async {
    if (!await _authService.isLoggedIn()) return;
    try {
      final uri = Uri.parse('$baseUrl/items/stats')
          .replace(queryParameters: {'basket_id': basketId});
      final response = await http
          .get(uri, headers: await _getHeaders())
          .timeout(const Duration(seconds: 10));
      _checkAuthError(response);
      // A proxy's page or an unknown format must not be cached for an hour.
      if (response.statusCode == 200) {
        BasketStats.parse(response.body);
        await _recommendations.save(basketId, response.body);
      }
    } catch (e) {
      debugPrint('[ApiService] refreshBasketStats error: $e');
      if (e is UnauthorizedException) rethrow;
    }
  }

  Future<({BasketStats stats, DateTime fetchedAt})?> cachedBasketStats(
    String basketId,
  ) => _recommendations.cached(basketId);

  Future<Map<String, DateTime>> dismissedRecommendations(String basketId) =>
      _recommendations.dismissed(basketId);

  Future<void> dismissRecommendation(String basketId, String itemId) =>
      _recommendations.dismiss(basketId, itemId);

  Future<void> buyItem(
    String basketId,
    String name,
    String canonicalItemId,
    String shopId,
  ) async {
    final deviceId = await _deviceId.getDeviceId();
    await _commands.buyBasketItem(
      basketId: basketId,
      name: name,
      canonicalItemId: canonicalItemId,
      shopId: shopId,
      deviceId: deviceId,
    );
    unawaited(_syncService.sync());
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

  // [collection] is 'baskets' or 'shops'.

  Future<List<Member>> listMembers(String collection, String id) async {
    final response = await _sharingRequest(
      () async => http.get(
        Uri.parse('$baseUrl/$collection/$id/members'),
        headers: await _getHeaders(),
      ),
    );
    final data = json.decode(response.body) as List<dynamic>;
    return data
        .map((row) => Member.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  /// People who share any basket or shop with you, to suggest when sharing.
  Future<List<Member>> contacts() async {
    final response = await _sharingRequest(
      () async => http.get(
        Uri.parse('$baseUrl/sharing/contacts'),
        headers: await _getHeaders(),
      ),
    );
    final data = json.decode(response.body) as List<dynamic>;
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

  Future<http.Response> _sharingRequest(
    Future<http.Response> Function() send,
  ) async {
    final http.Response response;
    try {
      response = await send().timeout(const Duration(seconds: 10));
    } catch (_) {
      throw SharingException(SharingError.offline);
    }
    _checkAuthError(response);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    }
    if (response.statusCode == 403 &&
        response.body.contains('login_required')) {
      throw SharingException(SharingError.loginRequired);
    }
    if (response.statusCode == 409 && response.body.contains('own_email')) {
      throw SharingException(SharingError.ownEmail);
    }
    if (response.statusCode == 404 &&
        response.body.contains('user_not_found')) {
      throw SharingException(SharingError.userNotFound);
    }
    if (response.statusCode == 404) {
      throw SharingException(SharingError.notFound);
    }
    throw SharingException(SharingError.unknown);
  }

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
    return ShopGraph.fromJson(
      json.decode(response.body) as Map<String, dynamic>,
    );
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
    final data = json.decode(response.body) as List<dynamic>;
    return data
        .map((row) => Consumption.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  Future<List<String>> shopItemOrder(String shopId) =>
      _replica.shopItemOrder(shopId);

  Future<List<BasketMetadata>> listBaskets() => _replica.listBaskets();

  Future<List<RemovedItem>> recentlyRemoved(String basketId) =>
      _replica.recentlyRemoved(basketId);

  Future<void> restoreRemovedItem(RemovedItem removed) async {
    final deviceId = await _deviceId.getDeviceId();
    await _commands.restoreRemovedItem(removed, deviceId: deviceId);
    unawaited(_syncService.sync());
  }

  Future<Basket?> getBasket(String id, {String? shopId}) =>
      _replica.getBasket(id, shopId: shopId);

  Future<String> createBasket(String name) async {
    final deviceId = await _deviceId.getDeviceId();
    final basketId = await _commands.createBasket(name, deviceId: deviceId);
    unawaited(_syncService.sync());
    return basketId;
  }

  Future<void> deleteBasket(String basketId) async {
    final deviceId = await _deviceId.getDeviceId();
    await _commands.deleteBasket(basketId: basketId, deviceId: deviceId);
    unawaited(_syncService.sync());
  }

  Future<void> renameBasket(String basketId, String name) async {
    final deviceId = await _deviceId.getDeviceId();
    await _commands.renameBasket(
      basketId: basketId,
      name: name,
      deviceId: deviceId,
    );
    unawaited(_syncService.sync());
  }

  Future<void> addItemToBasket(
    String basketId,
    String itemName, {
    String amount = '',
    String? canonicalItemId,
  }) async {
    final deviceId = await _deviceId.getDeviceId();
    await _commands.addBasketItem(
      basketId: basketId,
      name: itemName,
      amount: amount,
      canonicalItemId: canonicalItemId,
      deviceId: deviceId,
    );
    unawaited(_syncService.sync());
  }

  Future<void> setItemAmount(
    String basketId,
    String itemId,
    String amount,
  ) async {
    final deviceId = await _deviceId.getDeviceId();
    await _commands.setBasketItemAmount(
      basketId: basketId,
      basketItemId: itemId,
      amount: amount,
      deviceId: deviceId,
    );
    unawaited(_syncService.sync());
  }

  Future<void> removeItemFromBasket(String basketId, String itemId) =>
      removeItemsFromBasket(basketId, [itemId]);

  Future<void> removeItemsFromBasket(
    String basketId,
    Iterable<String> itemIds,
  ) async {
    final deviceId = await _deviceId.getDeviceId();
    await _commands.removeBasketItems(
      basketId: basketId,
      basketItemIds: itemIds,
      deviceId: deviceId,
    );
    unawaited(_syncService.sync());
  }

  Future<void> moveItems(
    String sourceBasketId,
    Iterable<String> itemIds,
    String targetBasketId,
  ) async {
    final deviceId = await _deviceId.getDeviceId();
    await _commands.moveBasketItems(
      sourceBasketId: sourceBasketId,
      basketItemIds: itemIds,
      targetBasketId: targetBasketId,
      deviceId: deviceId,
    );
    unawaited(_syncService.sync());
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
    unawaited(_syncService.sync());
  }

  Future<List<ShopMetadata>> listShops() => _replica.listShops();

  Future<String> createShop(String name) async {
    final deviceId = await _deviceId.getDeviceId();
    final shopId = await _commands.createShop(name, deviceId: deviceId);
    unawaited(_syncService.sync());
    return shopId;
  }

  Future<void> renameShop(String shopId, String name) async {
    final deviceId = await _deviceId.getDeviceId();
    await _commands.renameShop(shopId: shopId, name: name, deviceId: deviceId);
    unawaited(_syncService.sync());
  }

  Future<void> setShopLocation(String shopId, GeoPoint? location) async {
    final deviceId = await _deviceId.getDeviceId();
    await _commands.setShopLocation(
      shopId: shopId,
      location: location,
      deviceId: deviceId,
    );
    unawaited(_syncService.sync());
  }

  Future<void> deleteShop(String shopId) async {
    final deviceId = await _deviceId.getDeviceId();
    await _commands.deleteShop(shopId: shopId, deviceId: deviceId);
    unawaited(_syncService.sync());
  }
}

enum SharingError {
  userNotFound,
  ownEmail,
  notFound,
  loginRequired,
  offline,
  unknown,
}

class SharingException implements Exception {
  final SharingError error;
  SharingException(this.error);

  @override
  String toString() => 'SharingException($error)';
}

class UnauthorizedException implements Exception {
  final String message;
  UnauthorizedException(this.message);

  @override
  String toString() => message;
}
