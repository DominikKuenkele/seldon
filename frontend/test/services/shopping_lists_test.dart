import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:seldon/models/basket.dart';
import 'package:seldon/models/basket_metadata.dart';
import 'package:seldon/models/removed_item.dart';
import 'package:seldon/models/shop_metadata.dart';
import 'package:seldon/services/api_service.dart';
import 'package:seldon/services/removed_items.dart';
import 'package:seldon/services/shopping_lists.dart';

import '../support/fakes.dart';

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

  @override
  Future<List<String>> shopItemOrder(String shopId) async => [];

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
  Future<void> consumeItem(String basketId, String itemId, String shopId) =>
      removeItemFromBasket(basketId, itemId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

List<String> itemNames(ShoppingLists lists) =>
    lists.contents!.items.map((item) => item.name).toList();

void main() {
  late FakeApi api;
  late InMemoryKeyValueStore storage;
  late ShoppingLists lists;

  setUp(() {
    storage = InMemoryKeyValueStore();
    api = FakeApi()
      ..baskets.addAll({'home': 'Home', 'party': 'Party'})
      ..shops.addAll({'market': 'Market', 'bakery': 'Bakery'})
      ..items.addAll({
        'home': ['Milk', 'Bread'],
        'party': ['Chips'],
      });
    lists = ShoppingLists(api: api, storage: storage);
  });

  tearDown(() => lists.dispose());

  test(
    'is loading until the first reload, then selects the first entries',
    () async {
      expect(lists.isLoadingLists, isTrue);
      expect(lists.currentBasket, isNull);

      await lists.reload();

      expect(lists.isLoadingLists, isFalse);
      expect(lists.currentBasket?.id, 'home');
      expect(lists.currentShop?.id, 'market');
      expect(itemNames(lists), ['Milk', 'Bread']);
      expect(api.contentsReadForShops.last, 'market');
    },
  );

  test('keeps the chosen basket and shop across reloads', () async {
    await lists.reload();
    lists.selectBasket('party');
    lists.selectShop('bakery');
    await lists.reload();

    expect(lists.currentBasket?.id, 'party');
    expect(lists.currentShop?.id, 'bakery');
    expect(itemNames(lists), ['Chips']);
    expect(api.contentsReadForShops.last, 'bakery');
  });

  test('restores the chosen basket and shop after a restart', () async {
    await lists.reload();
    lists.selectBasket('party');
    lists.selectShop('bakery');

    final restarted = ShoppingLists(api: api, storage: storage);
    addTearDown(restarted.dispose);
    await restarted.reload();

    expect(restarted.currentBasket?.id, 'party');
    expect(restarted.currentShop?.id, 'bakery');
    expect(restarted.hasManualShopChoice, isFalse);
    expect(itemNames(restarted), ['Chips']);
  });

  test('remembers a newly created basket and shop', () async {
    await lists.reload();
    await lists.createBasket('Camping');
    await lists.createShop('Kiosk');

    final restarted = ShoppingLists(api: api, storage: storage);
    addTearDown(restarted.dispose);
    await restarted.reload();

    expect(restarted.currentBasket?.name, 'Camping');
    expect(restarted.currentShop?.name, 'Kiosk');
  });

  test(
    'falls back to the first entries when the remembered ones are gone',
    () async {
      await lists.reload();
      lists.selectBasket('party');
      lists.selectShop('bakery');
      api.baskets.remove('party');
      api.shops.remove('bakery');

      final restarted = ShoppingLists(api: api, storage: storage);
      addTearDown(restarted.dispose);
      await restarted.reload();

      expect(restarted.currentBasket?.id, 'home');
      expect(restarted.currentShop?.id, 'market');
    },
  );

  test('shows no items while the other basket is loading', () async {
    await lists.reload();
    api.holdReads = true;
    lists.selectBasket('party');

    expect(lists.currentBasket?.id, 'party');
    expect(lists.contents, isNull);

    await pumpEventQueue();
    api.heldReads.single.complete();
    await pumpEventQueue();
    expect(itemNames(lists), ['Chips']);
  });

  test(
    'falls back to the first basket when the selected one is deleted',
    () async {
      await lists.reload();
      lists.selectBasket('party');
      await lists.deleteBasket('party');

      expect(lists.currentBasket?.id, 'home');
      expect(itemNames(lists), ['Milk', 'Bread']);
    },
  );

  test('has no basket and no items once the last basket is deleted', () async {
    await lists.reload();
    await lists.deleteBasket('home');
    await lists.deleteBasket('party');

    expect(lists.baskets, isEmpty);
    expect(lists.currentBasket, isNull);
    expect(lists.contents, isNull);
  });

  test('has no shop once the last shop is deleted', () async {
    await lists.reload();
    await lists.deleteShop('market');
    expect(lists.currentShop?.id, 'bakery');

    await lists.deleteShop('bakery');
    expect(lists.currentShop, isNull);
    expect(itemNames(lists), ['Milk', 'Bread']);
    expect(api.contentsReadForShops.last, isNull);
  });

  test('selects a newly created basket and shop', () async {
    await lists.reload();
    await lists.createBasket('Camping');
    await lists.createShop('Kiosk');

    expect(lists.currentBasket?.name, 'Camping');
    expect(lists.currentShop?.name, 'Kiosk');
    expect(itemNames(lists), isEmpty);
  });

  test('shows item changes without passing through loading', () async {
    await lists.reload();
    final seen = <Basket?>[];
    lists.addListener(() => seen.add(lists.contents));

    await lists.addItem('Eggs');
    await lists.removeItem('home', 'Milk');
    await lists.consumeItem('home', 'Bread', 'market');

    expect(seen, isNot(contains(isNull)));
    expect(itemNames(lists), ['Eggs']);
  });

  test('ignores an older lists load that finishes after a newer one', () async {
    await lists.reload();
    api.holdReads = true;
    final older = lists.reload();
    await pumpEventQueue();
    api.baskets.remove('party');
    final newer = lists.reload();
    await pumpEventQueue();

    api.heldReads[1].complete();
    await pumpEventQueue();
    api.heldReads[2].complete();
    await pumpEventQueue();
    api.heldReads[0].complete();
    await Future.wait([older, newer]);

    expect(lists.baskets.map((b) => b.id), ['home']);
  });

  test('ignores an older items load that finishes after a newer one', () async {
    await lists.reload();
    api.holdReads = true;
    lists.selectBasket('home');
    await pumpEventQueue();
    final removal = lists.removeItem('home', 'Milk');
    await pumpEventQueue();

    api.heldReads[1].complete();
    await removal;
    api.heldReads[0].complete();
    await pumpEventQueue();

    expect(itemNames(lists), ['Bread']);
  });

  test('reports a failed items load and recovers on the next one', () async {
    await lists.reload();
    api.failContents = true;
    lists.selectBasket('party');
    await pumpEventQueue();

    expect(lists.contents, isNull);
    expect(lists.contentsFailed, isTrue);

    api.failContents = false;
    await lists.reload();
    expect(lists.contentsFailed, isFalse);
    expect(itemNames(lists), ['Chips']);
  });

  test('a load finishing after dispose does not notify', () async {
    await lists.reload();
    api.holdReads = true;
    final pending = lists.reload();
    await pumpEventQueue();
    lists.dispose();
    api.holdReads = false;
    api.heldReads.single.complete();
    await pending;

    lists = ShoppingLists(api: api, storage: storage);
  });

  test(
    'an amount for an item already in the basket replaces its amount',
    () async {
      await lists.reload();

      final replaced = await lists.addItem(' MILK ', amount: '2');
      final added = await lists.addItem('Eggs', amount: '6');

      expect(replaced?.name, 'Milk');
      expect(replaced?.amount, '');
      expect(added, isNull);
      expect(lists.contents!.items.map((item) => (item.name, item.amount)), [
        ('Milk', '2'),
        ('Bread', ''),
        ('Eggs', '6'),
      ]);
    },
  );

  RemovedItem removedFrom(String basketId, String name, DateTime at) =>
      RemovedItem(
        id: name,
        basketId: basketId,
        name: name,
        amount: '',
        canonicalItemId: '',
        reason: RemovalReason.deleted,
        removedAt: at,
      );

  test(
    'offers the current list\'s recently removed items to restore',
    () async {
      api.removed.addAll([
        removedFrom('home', 'Eggs', DateTime.now()),
        removedFrom('party', 'Cake', DateTime.now()),
      ]);
      await lists.reload();

      expect(lists.recentlyRemoved.map((item) => item.name), ['Eggs']);

      await lists.restoreRemovedItem(lists.recentlyRemoved.single);

      expect(lists.recentlyRemoved, isEmpty);
      expect(itemNames(lists), ['Milk', 'Bread', 'Eggs']);
    },
  );

  test('the offer ends on its own once the entry is too old', () async {
    final almostExpired = DateTime.now().subtract(
      removedItemsWindow - const Duration(milliseconds: 200),
    );
    api.removed.add(removedFrom('home', 'Eggs', almostExpired));
    await lists.reload();
    expect(lists.recentlyRemoved, hasLength(1));

    await Future<void>.delayed(const Duration(milliseconds: 400));
    await pumpEventQueue();

    expect(lists.recentlyRemoved, isEmpty);
  });
}
