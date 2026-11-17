import 'dart:async';

import 'package:seldon/models/basket.dart';
import 'package:seldon/models/basket_metadata.dart';
import 'package:seldon/models/item.dart';
import 'package:seldon/models/recommendation.dart';
import 'package:seldon/models/removed_item.dart';
import 'package:seldon/models/shop_metadata.dart';
import 'package:seldon/services/api_service.dart';
import 'package:seldon/services/removed_items.dart';

class FakeApi implements ApiService {
  final Map<String, String> baskets = {};
  final Map<String, String> shops = {};
  final Map<String, List<String>> items = {};
  final Map<String, String> amounts = {};
  final List<String?> contentsReadForShops = [];
  bool failContents = false;
  bool holdReads = false;
  final List<Completer<void>> heldReads = [];
  int _nextId = 0;

  Future<void> _read() async {
    if (!holdReads) return;
    final gate = Completer<void>();
    heldReads.add(gate);
    await gate.future;
  }

  @override
  Future<List<BasketMetadata>> listBaskets() async {
    final snapshot = [
      for (final MapEntry(:key, :value) in baskets.entries)
        BasketMetadata(id: key, name: value),
    ];
    await _read();
    return snapshot;
  }

  @override
  Future<List<ShopMetadata>> listShops() async => [
    for (final MapEntry(:key, :value) in shops.entries)
      ShopMetadata(id: key, name: value),
  ];

  @override
  Future<Basket?> getBasket(String id, {String? shopId}) async {
    contentsReadForShops.add(shopId);
    if (failContents) throw StateError('database closed');
    final name = baskets[id];
    final snapshot = name == null
        ? null
        : Basket(
            id: id,
            name: name,
            items: [
              for (final item in items[id] ?? <String>[])
                BasketItem(
                  itemId: item,
                  name: item,
                  amount: amounts[item] ?? '',
                  canonicalItemId: item,
                ),
            ],
          );
    await _read();
    return snapshot;
  }

  final Map<String, List<String>> orders = {};

  @override
  Future<List<String>> shopItemOrder(String shopId) async =>
      orders[shopId] ?? [];

  String? statsPayload;
  DateTime statsFetchedAt = DateTime.now();
  int statsRefreshes = 0;
  final Map<String, DateTime> dismissed = {};
  final List<String> bought = [];

  @override
  Future<void> refreshBasketStats(String basketId) async => statsRefreshes++;

  @override
  Future<({BasketStats stats, DateTime fetchedAt})?> cachedBasketStats(
    String basketId,
  ) async => statsPayload == null
      ? null
      : (stats: BasketStats.parse(statsPayload!), fetchedAt: statsFetchedAt);

  @override
  Future<Map<String, DateTime>> dismissedRecommendations(
    String basketId,
  ) async => dismissed;

  @override
  Future<void> dismissRecommendation(String basketId, String itemId) async =>
      dismissed[itemId] = DateTime.now();

  @override
  Future<void> buyItem(
    String basketId,
    String name,
    String canonicalItemId,
    String shopId,
  ) async => bought.add(name);

  final List<RemovedItem> removed = [];

  @override
  Future<List<RemovedItem>> recentlyRemoved(String basketId) async => [
    for (final item in removed)
      if (item.basketId == basketId &&
          DateTime.now().difference(item.removedAt) < removedItemsWindow)
        item,
  ];

  @override
  Future<void> restoreRemovedItem(RemovedItem item) async {
    removed.remove(item);
    (items[item.basketId] ??= []).add(item.name);
  }

  @override
  Future<String> createBasket(String name) async {
    final id = 'basket-${_nextId++}';
    baskets[id] = name;
    return id;
  }

  @override
  Future<void> deleteBasket(String basketId) async => baskets.remove(basketId);

  @override
  Future<String> createShop(String name) async {
    final id = 'shop-${_nextId++}';
    shops[id] = name;
    return id;
  }

  @override
  Future<void> deleteShop(String shopId) async => shops.remove(shopId);

  @override
  Future<void> addItemToBasket(
    String basketId,
    String itemName, {
    String amount = '',
    String? canonicalItemId,
  }) async {
    (items[basketId] ??= []).add(itemName);
    amounts[itemName] = amount;
  }

  @override
  Future<void> setItemAmount(
    String basketId,
    String itemId,
    String amount,
  ) async => amounts[itemId] = amount;

  @override
  Future<void> removeItemFromBasket(String basketId, String itemId) async =>
      items[basketId]?.remove(itemId);

  @override
  Future<void> removeItemsFromBasket(
    String basketId,
    Iterable<String> itemIds,
  ) async {
    for (final itemId in itemIds) {
      items[basketId]?.remove(itemId);
    }
  }

  @override
  Future<void> moveItems(
    String sourceBasketId,
    Iterable<String> itemIds,
    String targetBasketId,
  ) async {
    for (final itemId in itemIds) {
      if (items[sourceBasketId]?.remove(itemId) ?? false) {
        (items[targetBasketId] ??= []).add(itemId);
      }
    }
  }

  @override
  Future<void> consumeItem(String basketId, String itemId, String shopId) =>
      removeItemFromBasket(basketId, itemId);

  List<Item> searchResults = [];
  final List<String> deletedItems = [];

  @override
  Future<List<Item>> searchItems(String query, String basketId) async =>
      searchResults;

  @override
  Future<void> deleteItem(String itemId) async => deletedItems.add(itemId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
