import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:seldon/models/basket.dart';
import 'package:seldon/models/removed_item.dart';
import 'package:seldon/services/home_widgets.dart';
import 'package:seldon/services/removed_items.dart';
import 'package:seldon/services/shopping_lists.dart';

import '../support/fake_api.dart';
import '../support/fakes.dart';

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

  test('a tap on a widget opens its list and shop', () async {
    await lists.reload();

    lists.openFromWidget(
      const WidgetLaunch(basketId: 'party', shopId: 'bakery'),
    );
    await pumpEventQueue();

    expect(lists.currentBasket?.id, 'party');
    expect(lists.currentShop?.id, 'bakery');
    expect(lists.hasManualShopChoice, isTrue);
    expect(itemNames(lists), ['Chips']);
  });

  group('editing an item', () {
    BasketItem milk() =>
        lists.contents!.items.firstWhere((item) => item.name == 'Milk');

    setUp(() async {
      api.amounts['Milk'] = '1l';
      await lists.reload();
    });

    test('sets its amount', () async {
      await lists.editItem(milk().itemId, 'Milk', amount: '2l');

      expect(milk().amount, '2l');
      expect(itemNames(lists), ['Milk', 'Bread']);
    });

    test('clears its amount', () async {
      await lists.editItem(milk().itemId, 'milk');

      expect(milk().amount, '');
    });

    test('replaces it under a new name', () async {
      await lists.editItem(milk().itemId, 'Oat milk', amount: '2');

      expect(itemNames(lists), ['Bread', 'Oat milk']);
      expect(api.amounts['Oat milk'], '2');
    });

    test('merged without an amount, keeps the other entry\'s', () async {
      api.amounts['Bread'] = '3';
      await lists.reload();

      await lists.editItem(milk().itemId, 'Bread');

      expect(itemNames(lists), ['Bread']);
      expect(api.amounts['Bread'], '3');
    });

    test('does nothing once the entry is gone', () async {
      final gone = milk().itemId;
      await lists.removeItem('home', gone);

      await lists.editItem(gone, 'Milk', amount: '2l');

      expect(itemNames(lists), ['Bread']);
    });

    test('under the name of another entry, merges into that one', () async {
      await lists.editItem(milk().itemId, 'Bread', amount: '3');

      expect(itemNames(lists), ['Bread']);
      expect(api.amounts['Bread'], '3');
    });
  });

  group('recommendations', () {
    String stats(Map<String, int> daysAgo) => jsonEncode({
      'config': {
        'due_fraction': 0.9,
        'max_overdue_factor': 3.0,
        'recent_days': 2,
        'max_shown': 5,
      },
      'items': [
        for (final MapEntry(key: name, value: days) in daysAgo.entries)
          {
            'item_id': name,
            'name': name,
            'purchase_days': 4,
            'last_purchase_ms': DateTime.now()
                .subtract(Duration(days: days))
                .millisecondsSinceEpoch,
            'interval_days': 7.0,
            'shop_ids': ['market'],
          },
      ],
    });

    List<(String, bool)> shown(ShoppingLists lists) => [
      for (final item in lists.displayedItems) (item.name, item.recommended),
    ];

    setUp(() {
      api.orders['market'] = ['Milk', 'Eggs', 'Bread'];
      api.statsPayload = stats({'Eggs': 7, 'Bread': 7});
    });

    test(
      'are off until switched on, then stand in the shop\'s order',
      () async {
        await lists.reload();
        expect(shown(lists), [('Milk', false), ('Bread', false)]);

        await lists.setRecommendationsOn(true);

        expect(shown(lists), [
          ('Milk', false),
          ('Eggs', true),
          ('Bread', false),
        ], reason: 'Bread is on the list already');
      },
    );

    test('stay on for the whole device, whichever list is shown', () async {
      await lists.reload();
      await lists.setRecommendationsOn(true);

      final restarted = ShoppingLists(api: api, storage: storage);
      addTearDown(restarted.dispose);
      await restarted.reload();
      restarted.selectBasket('party');
      await pumpEventQueue();

      expect(restarted.recommendationsOn, isTrue);
    });

    test('a purchase holds the item back, the cached statistics not knowing it yet', () async {
      api.orders['market'] = ['Milk', 'Eggs', 'Bread'];
      api.statsPayload = stats({'Eggs': 7, 'Milk': 7});
      await lists.reload();
      await lists.setRecommendationsOn(true);
      List<String> recommended() => [
        for (final item in lists.displayedItems)
          if (item.recommended) item.name,
      ];
      expect(recommended(), ['Eggs']);

      await lists.buyRecommendation(
        lists.displayedItems.firstWhere((item) => item.name == 'Eggs'),
        basketId: 'home',
        shopId: 'market',
      );
      await lists.consumeItem('home', 'Milk', 'market');

      expect(recommended(), isEmpty);
      expect(api.dismissed.keys, unorderedEquals(['Eggs', 'Milk']));
    });

    test(
      'an entry without a catalog id yet still counts as on the list',
      () async {
        api.items['home'] = ['Milk', 'Bread', 'eggs'];
        await lists.reload();
        await lists.setRecommendationsOn(true);

        expect([
          for (final item in lists.displayedItems)
            if (item.recommended) item,
        ], isEmpty);
      },
    );

    test('a broken cache leaves the list alone', () async {
      api.statsPayload = '<html>captive portal</html>';
      await lists.reload();

      expect(lists.contentsFailed, isFalse);
      expect(itemNames(lists), ['Milk', 'Bread']);
      expect(lists.hasRecommendationStats, isFalse);
    });

    test('switching on fetches fresh statistics right away', () async {
      await lists.reload();
      await lists.setRecommendationsOn(true);

      expect(api.statsRefreshes, 1);
    });

    test('while on, the statistics are refreshed once an hour old', () async {
      await storage.write('recommendations_on', 'true');
      await lists.reload();
      expect(api.statsRefreshes, 0);

      final later = ShoppingLists(api: api, storage: storage);
      addTearDown(later.dispose);
      api.statsFetchedAt = DateTime.now().subtract(const Duration(hours: 2));
      await later.reload();
      await pumpEventQueue();

      expect(api.statsRefreshes, 1);
    });

    test(
      'ticked off is bought, deleted is dismissed, tapped is taken over',
      () async {
        api.statsPayload = stats({'Eggs': 7, 'Cheese': 7, 'Butter': 8});
        api.orders['market'] = ['Milk', 'Eggs', 'Cheese', 'Butter', 'Bread'];
        await lists.reload();
        await lists.setRecommendationsOn(true);
        BasketItem recommended(String name) =>
            lists.displayedItems.firstWhere((item) => item.name == name);

        await lists.buyRecommendation(
          recommended('Eggs'),
          basketId: 'home',
          shopId: 'market',
        );
        await lists.dismissRecommendation(
          recommended('Cheese'),
          basketId: 'home',
        );
        await lists.acceptRecommendation(recommended('Butter'));

        expect(api.bought, ['Eggs']);
        expect(api.dismissed.keys, unorderedEquals(['Eggs', 'Cheese']));
        expect(api.items['home'], ['Milk', 'Bread', 'Butter']);
        expect([
          for (final item in lists.displayedItems)
            if (item.recommended) item.name,
        ], isEmpty);
      },
    );
  });
}
