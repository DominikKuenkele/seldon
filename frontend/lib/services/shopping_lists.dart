import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/basket.dart';
import '../models/basket_metadata.dart';
import '../models/item_entry.dart';
import '../models/recommendation.dart';
import '../models/removed_item.dart';
import '../models/shop_metadata.dart';
import 'api_service.dart';
import 'home_widgets.dart';
import 'key_value_store.dart';
import 'removed_items.dart';
import 'replica_repository.dart';

class ShoppingLists extends ChangeNotifier {
  final ApiService _api;
  final KeyValueStore _storage;

  ShoppingLists({ApiService? api, KeyValueStore? storage})
    : _api = api ?? ApiService(),
      _storage = storage ?? const SecureKeyValueStore();

  static const _basketKey = 'selected_basket_id';
  static const _shopKey = 'selected_shop_id';
  static const _recommendationsKey = 'recommendations_on';
  static const _statsMaxAge = Duration(hours: 1);
  static const _statsRetry = Duration(minutes: 5);

  List<BasketMetadata> _baskets = [];
  List<ShopMetadata> _shops = [];
  bool _listsLoaded = false;
  String? _chosenBasketId;
  String? _chosenShopId;
  bool _manualShopChoice = false;
  Basket? _contents;
  String? _contentsShopId;
  List<String> _shopOrder = [];
  List<RemovedItem> _recentlyRemoved = [];
  List<Recommendation> _recommendations = [];
  bool _recommendationsOn = false;
  bool _hasStats = false;
  final Map<String, DateTime> _statsAttempts = {};
  Timer? _recentlyRemovedExpiry;
  bool _contentsFailed = false;
  bool _disposed = false;
  // An older load finishing late would bring back what a newer one removed.
  int _listsLoad = 0;
  int _contentsLoad = 0;

  List<BasketMetadata> get baskets => _baskets;
  List<ShopMetadata> get shops => _shops;
  bool get isLoadingLists => !_listsLoaded;
  bool get hasManualShopChoice => _manualShopChoice;

  BasketMetadata? get currentBasket =>
      _pick(_baskets, _chosenBasketId, (b) => b.id);
  ShopMetadata? get currentShop => _pick(_shops, _chosenShopId, (s) => s.id);

  Basket? get contents => _contentsAreCurrent ? _contents : null;
  List<String> get shopOrder => _contentsAreCurrent ? _shopOrder : const [];
  List<RemovedItem> get recentlyRemoved =>
      _contentsAreCurrent ? _recentlyRemoved : const [];
  bool get recommendationsOn => _recommendationsOn;
  bool get hasRecommendations =>
      _contentsAreCurrent && _recommendations.isNotEmpty;

  /// False before the first statistics arrived, e.g. switched on while offline.
  bool get hasRecommendationStats => _hasStats;

  /// The entries with the recommendations in their place in the shop's order, while on.
  List<BasketItem> get displayedItems {
    final items = contents?.items ?? const <BasketItem>[];
    if (!_recommendationsOn || !hasRecommendations) return items;
    return applyShopOrder([
      ...items,
      for (final recommendation in _recommendations)
        BasketItem(
          itemId: recommendationKey(recommendation.itemId),
          name: recommendation.name,
          canonicalItemId: recommendation.itemId,
          recommended: true,
        ),
    ], _shopOrder);
  }

  static String recommendationKey(String itemId) => 'recommended:$itemId';
  bool get contentsFailed => _contentsFailed;

  bool get _contentsAreCurrent =>
      _contents != null &&
      _contents!.id == currentBasket?.id &&
      _contentsShopId == currentShop?.id;

  static T? _pick<T>(List<T> all, String? chosenId, String Function(T) id) {
    for (final entry in all) {
      if (id(entry) == chosenId) return entry;
    }
    return all.firstOrNull;
  }

  Future<void> reload() async {
    final load = ++_listsLoad;
    if (!_listsLoaded) await _restoreChoice();
    final (baskets, shops) = await (_api.listBaskets(), _api.listShops()).wait;
    if (load != _listsLoad) return;
    _baskets = baskets;
    _shops = shops;
    _listsLoaded = true;
    _notify();
    await _loadContents();
  }

  static Future<(String?, String?)> rememberedChoice([
    KeyValueStore storage = const SecureKeyValueStore(),
  ]) => (storage.read(_basketKey), storage.read(_shopKey)).wait;

  // A restored shop is no manual choice, so arriving at another shop's
  // location still selects that one.
  Future<void> _restoreChoice() async {
    _recommendationsOn = await _storage.read(_recommendationsKey) == 'true';
    final (basketId, shopId) = await rememberedChoice(_storage);
    _chosenBasketId ??= basketId;
    _chosenShopId ??= shopId;
  }

  void _chooseBasketId(String id) {
    _chosenBasketId = id;
    unawaited(_storage.write(_basketKey, id));
  }

  void _chooseShopId(String id) {
    _chosenShopId = id;
    unawaited(_storage.write(_shopKey, id));
  }

  void selectBasket(String id) {
    _chooseBasketId(id);
    _notify();
    _loadContents();
  }

  void openFromWidget(WidgetLaunch launch) {
    _chooseBasketId(launch.basketId);
    if (launch.shopId.isNotEmpty) {
      _manualShopChoice = true;
      _chooseShopId(launch.shopId);
    }
    _notify();
    _loadContents();
  }

  void selectShop(String id) {
    _manualShopChoice = true;
    _chooseShop(id);
  }

  void autoSelectShop(String id) {
    if (_manualShopChoice || currentShop?.id == id) return;
    if (!_shops.any((shop) => shop.id == id)) return;
    _chooseShop(id);
  }

  void clearManualShopChoice() => _manualShopChoice = false;

  void _chooseShop(String id) {
    _chooseShopId(id);
    _notify();
    _loadContents();
  }

  Future<void> _loadContents() async {
    final basketId = currentBasket?.id;
    final shopId = currentShop?.id;
    if (basketId == null) {
      unawaited(publishHomeWidgets());
      return;
    }
    final load = ++_contentsLoad;
    try {
      final contents = await _api.getBasket(basketId, shopId: shopId);
      final order = shopId == null
          ? <String>[]
          : await _api.shopItemOrder(shopId);
      final removed = await _api.recentlyRemoved(basketId);
      // Also while off, for the toggle's dot.
      final recommendations = await _recommend(
        basketId,
        shopId,
        contents,
        order,
      );
      if (load != _contentsLoad) return;
      _recommendations = recommendations;
      _contents = contents ?? Basket(id: basketId, name: '', items: []);
      _contentsShopId = shopId;
      _shopOrder = order;
      _recentlyRemoved = removed;
      _expireRecentlyRemoved();
      _contentsFailed = false;
    } catch (_) {
      if (load != _contentsLoad) return;
      _contentsFailed = true;
    }
    _notify();
    unawaited(publishHomeWidgets());
  }

  // Never fails: a broken cache must not take the list down with it.
  Future<List<Recommendation>> _recommend(
    String basketId,
    String? shopId,
    Basket? contents,
    List<String> order, {
    bool refresh = true,
  }) async {
    try {
      return await _recommendFromCache(
        basketId,
        shopId,
        contents,
        order,
        refresh: refresh,
      );
    } catch (error) {
      debugPrint('[ShoppingLists] recommendations failed: $error');
      _hasStats = false;
      return const [];
    }
  }

  Future<List<Recommendation>> _recommendFromCache(
    String basketId,
    String? shopId,
    Basket? contents,
    List<String> order, {
    required bool refresh,
  }) async {
    final cached = await _api.cachedBasketStats(basketId);
    _hasStats = cached != null;
    if (refresh &&
        (cached == null ||
            DateTime.now().difference(cached.fetchedAt) > _statsMaxAge)) {
      unawaited(_refreshStats(basketId));
    }
    if (cached == null) return const [];
    final items = contents?.items ?? const <BasketItem>[];
    // Also by name: an entry added offline has no catalog id yet.
    final namesOnList = {
      for (final item in items) ItemEntry.canonical(item.name),
    };
    return [
      for (final recommendation in recommend(
        stats: cached.stats,
        shopId: shopId,
        shopOrder: order,
        onList: {for (final item in items) item.canonicalItemId},
        dismissed: await _api.dismissedRecommendations(basketId),
        now: DateTime.now(),
      ))
        if (!namesOnList.contains(ItemEntry.canonical(recommendation.name)))
          recommendation,
    ];
  }

  // Offline it fails quietly and the cached statistics stay in use; the reload after it
  // would otherwise retry at once, forever.
  Future<void> _refreshStats(String basketId) async {
    final lastAttempt = _statsAttempts[basketId];
    final now = DateTime.now();
    if (lastAttempt != null && now.difference(lastAttempt) < _statsRetry) {
      return;
    }
    _statsAttempts[basketId] = now;
    try {
      await _api.refreshBasketStats(basketId);
    } catch (_) {
      return;
    }
    await _updateRecommendations(basketId);
  }

  // Only the recommendations: a whole load here would supersede the one running.
  Future<void> _updateRecommendations(String basketId) async {
    final shopId = _contentsShopId;
    if (_disposed || !_contentsAreCurrent || _contents!.id != basketId) return;
    final recommendations = await _recommend(
      basketId,
      shopId,
      _contents,
      _shopOrder,
      refresh: false,
    );
    if (_disposed ||
        !_contentsAreCurrent ||
        _contents!.id != basketId ||
        _contentsShopId != shopId) {
      return;
    }
    _recommendations = recommendations;
    _notify();
  }

  /// Switching on fetches fresh statistics right away instead of waiting for the hour.
  Future<void> setRecommendationsOn(bool on) async {
    _recommendationsOn = on;
    _notify();
    await _storage.write(_recommendationsKey, on ? 'true' : null);
    final basketId = currentBasket?.id;
    if (on && basketId != null) {
      _statsAttempts.remove(basketId);
      await _refreshStats(basketId);
    }
  }

  Future<void> acceptRecommendation(BasketItem recommendation) => addItem(
    recommendation.name,
    canonicalItemId: recommendation.canonicalItemId,
  );

  /// [basketId] and [shopId] as they were when ticked: the selection may have changed
  /// during the check-off animation.
  Future<void> buyRecommendation(
    BasketItem recommendation, {
    required String basketId,
    required String shopId,
  }) async {
    await _api.buyItem(
      basketId,
      recommendation.name,
      recommendation.canonicalItemId,
      shopId,
    );
    await _holdBackRecommendation(basketId, recommendation.canonicalItemId);
    await _loadContents();
  }

  // The cached statistics don't know this device's purchase yet, so the item would be
  // due again at once; held back like a dismissal until the next interval.
  Future<void> _holdBackRecommendation(String basketId, String itemId) async {
    if (itemId.isEmpty) return;
    await _api.dismissRecommendation(basketId, itemId);
  }

  Future<void> dismissRecommendation(
    BasketItem recommendation, {
    required String basketId,
  }) async {
    await _api.dismissRecommendation(basketId, recommendation.canonicalItemId);
    await _loadContents();
  }

  void _expireRecentlyRemoved() {
    _recentlyRemovedExpiry?.cancel();
    final oldest = _recentlyRemoved.lastOrNull;
    if (oldest == null) return;
    _recentlyRemovedExpiry = Timer(
      oldest.removedAt.add(removedItemsWindow).difference(DateTime.now()),
      _loadContents,
    );
  }

  Future<void> restoreRemovedItem(RemovedItem removed) async {
    await _api.restoreRemovedItem(removed);
    await _loadContents();
  }

  /// Returns the item already in the basket whose amount was replaced instead.
  Future<BasketItem?> addItem(
    String name, {
    String amount = '',
    String? canonicalItemId,
  }) async {
    final existing = amount.isEmpty ? null : _itemNamed(name);
    if (existing == null) {
      await _api.addItemToBasket(
        currentBasket!.id,
        name,
        amount: amount,
        canonicalItemId: canonicalItemId,
      );
    } else if (existing.amount != amount) {
      await _api.setItemAmount(currentBasket!.id, existing.itemId, amount);
    }
    await _loadContents();
    return existing;
  }

  /// Entries can't be renamed, so a changed name replaces the entry with the new one,
  /// or merges it into the entry of that name, whose amount an empty one keeps. Nothing
  /// happens when the entry is gone meanwhile (bought, deleted, another list shown).
  Future<void> editItem(
    String itemId,
    String name, {
    String amount = '',
    String? canonicalItemId,
  }) async {
    final current = contents;
    final item = current?.items
        .where((item) => item.itemId == itemId)
        .firstOrNull;
    if (current == null || item == null) return;
    final renamed = ItemEntry.canonical(name) != ItemEntry.canonical(item.name);
    final target = renamed ? _itemNamed(name) : item;
    if (target == null) {
      await _api.addItemToBasket(
        current.id,
        name,
        amount: amount,
        canonicalItemId: canonicalItemId,
      );
    } else if (target.amount != amount &&
        (target == item || amount.isNotEmpty)) {
      await _api.setItemAmount(current.id, target.itemId, amount);
    }
    if (renamed) await _api.removeItemFromBasket(current.id, item.itemId);
    await _loadContents();
  }

  BasketItem? _itemNamed(String name) {
    final canonical = ItemEntry.canonical(name);
    for (final item in contents?.items ?? const <BasketItem>[]) {
      if (ItemEntry.canonical(item.name) == canonical) return item;
    }
    return null;
  }

  Future<void> consumeItem(
    String basketId,
    String itemId,
    String shopId,
  ) async {
    final canonicalItemId = contents?.items
        .where((item) => item.itemId == itemId)
        .firstOrNull
        ?.canonicalItemId;
    await _api.consumeItem(basketId, itemId, shopId);
    if (canonicalItemId != null) {
      await _holdBackRecommendation(basketId, canonicalItemId);
    }
    await _loadContents();
  }

  Future<void> removeItem(String basketId, String itemId) async {
    await _api.removeItemFromBasket(basketId, itemId);
    await _loadContents();
  }

  Future<void> removeItems(String basketId, Iterable<String> itemIds) async {
    await _api.removeItemsFromBasket(basketId, itemIds);
    await _loadContents();
  }

  Future<void> moveItems(
    String sourceBasketId,
    Iterable<String> itemIds,
    String targetBasketId,
  ) async {
    await _api.moveItems(sourceBasketId, itemIds, targetBasketId);
    await _loadContents();
  }

  Future<void> createBasket(String name) async {
    _chooseBasketId(await _api.createBasket(name));
    await reload();
  }

  Future<void> createShop(String name) async {
    _manualShopChoice = true;
    _chooseShopId(await _api.createShop(name));
    await reload();
  }

  Future<void> renameBasket(String id, String name) async {
    await _api.renameBasket(id, name);
    await reload();
  }

  Future<void> renameShop(String id, String name) async {
    await _api.renameShop(id, name);
    await reload();
  }

  Future<void> setShopLocation(String id, GeoPoint? location) async {
    await _api.setShopLocation(id, location);
    await reload();
  }

  Future<void> deleteBasket(String id) async {
    await _api.deleteBasket(id);
    await reload();
  }

  Future<void> deleteShop(String id) async {
    await _api.deleteShop(id);
    await reload();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _recentlyRemovedExpiry?.cancel();
    super.dispose();
  }
}
