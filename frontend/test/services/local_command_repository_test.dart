import 'package:flutter_test/flutter_test.dart';
import 'package:seldon/generated/seldon_sync.pb.dart';
import 'package:seldon/models/removed_item.dart';
import 'package:seldon/models/shop_metadata.dart';
import 'package:seldon/services/database.dart';
import 'package:seldon/services/local_command_repository.dart';
import 'package:seldon/services/removed_items.dart';
import 'package:seldon/services/replica_repository.dart';

import '../support/fakes.dart';

const device = 'test-device';

void main() {
  late DatabaseService database;
  late LocalCommandRepository commands;
  late ReplicaRepository replica;

  setUp(() {
    database = newInMemoryDatabase();
    commands = LocalCommandRepository(database: database);
    replica = ReplicaRepository(database: database);
  });

  Future<List<CommandEnvelope>> outbox() async {
    final db = await database.database;
    final rows = await db.query('outbox_commands', orderBy: 'sequence');
    return rows
        .map((row) => CommandEnvelope.fromBuffer(row['command'] as List<int>))
        .toList();
  }

  Future<String> itemId(String basketId, String name) async =>
      (await replica.getBasket(basketId))!.items
          .firstWhere((item) => item.name == name)
          .itemId;

  test(
    'queued commands expect the versions the server will have reached by then',
    () async {
      final weekly = await commands.createBasket('Weekly', deviceId: device);
      final party = await commands.createBasket('Party', deviceId: device);
      final shop = await commands.createShop('Corner', deviceId: device);

      await commands.addBasketItem(
        basketId: weekly,
        name: 'Milk',
        deviceId: device,
      );
      await commands.addBasketItem(
        basketId: party,
        name: 'Chips',
        deviceId: device,
      );
      await commands.addBasketItem(
        basketId: weekly,
        name: 'Bread',
        deviceId: device,
      );
      await commands.removeBasketItem(
        basketId: weekly,
        basketItemId: await itemId(weekly, 'Milk'),
        deviceId: device,
      );
      await commands.consumeBasketItem(
        basketId: weekly,
        basketItemId: await itemId(weekly, 'Bread'),
        shopId: shop,
        deviceId: device,
      );
      await commands.deleteBasket(basketId: party, deviceId: device);

      final expectations = [
        for (final command in await outbox())
          if (command.hasAddBasketItem())
            (
              command.addBasketItem.basketId,
              command.addBasketItem.expectedBasketVersion.toInt(),
            )
          else if (command.hasRemoveBasketItem())
            (weekly, command.removeBasketItem.expectedBasketVersion.toInt())
          else if (command.hasConsumeBasketItem())
            (weekly, command.consumeBasketItem.expectedBasketVersion.toInt())
          else if (command.hasDeleteBasket())
            (party, command.deleteBasket.expectedVersion.toInt()),
      ];
      expect(expectations, [
        (weekly, 1),
        (party, 1),
        (weekly, 2),
        (weekly, 3),
        (weekly, 4),
        (party, 2),
      ]);
    },
  );

  test('the device shows its offline changes before they are synced', () async {
    final basket = await commands.createBasket('Weekly', deviceId: device);
    final shop = await commands.createShop('Corner', deviceId: device);
    for (final name in ['Milk', 'Bread', 'Eggs']) {
      await commands.addBasketItem(
        basketId: basket,
        name: name,
        deviceId: device,
      );
    }

    await commands.removeBasketItem(
      basketId: basket,
      basketItemId: await itemId(basket, 'Milk'),
      deviceId: device,
    );
    await commands.consumeBasketItem(
      basketId: basket,
      basketItemId: await itemId(basket, 'Eggs'),
      shopId: shop,
      deviceId: device,
    );
    await commands.addBasketItem(
      basketId: basket,
      name: 'Milk',
      deviceId: device,
    );

    final names = (await replica.getBasket(basket))!.items.map((i) => i.name);
    expect(names, ['Bread', 'Milk']);
  });

  test('a shop'
      's location is set and cleared offline like a rename', () async {
    final shop = await commands.createShop('Corner', deviceId: device);

    await commands.setShopLocation(
      shopId: shop,
      location: const GeoPoint(52.52, 13.405),
      deviceId: device,
    );
    expect(
      (await replica.listShops()).single.location,
      const GeoPoint(52.52, 13.405),
    );
    await commands.setShopLocation(
      shopId: shop,
      location: null,
      deviceId: device,
    );

    expect((await replica.listShops()).single.location, isNull);
    final sent = [
      for (final command in await outbox())
        if (command.hasSetShopLocation()) command.setShopLocation,
    ];
    expect(sent.map((set) => set.hasLocation()), [true, false]);
    expect(sent.first.location.latitude, 52.52);
    expect(sent.map((set) => set.expectedVersion.toInt()), [1, 2]);
  });

  test(
    'renames show offline and expect the versions the server will have',
    () async {
      final basket = await commands.createBasket('Weekly', deviceId: device);
      final shop = await commands.createShop('Corner', deviceId: device);
      await commands.addBasketItem(
        basketId: basket,
        name: 'Milk',
        deviceId: device,
      );

      await commands.renameBasket(
        basketId: basket,
        name: ' Groceries ',
        deviceId: device,
      );
      await commands.renameShop(shopId: shop, name: 'Market', deviceId: device);
      await commands.renameShop(shopId: shop, name: 'Bakery', deviceId: device);
      await commands.addBasketItem(
        basketId: basket,
        name: 'Bread',
        deviceId: device,
      );

      expect((await replica.listBaskets()).single.name, 'Groceries');
      expect((await replica.listShops()).single.name, 'Bakery');
      final sent = [
        for (final command in await outbox())
          if (command.hasRenameBasket())
            (command.renameBasket.name, command.renameBasket.expectedVersion)
          else if (command.hasRenameShop())
            (command.renameShop.name, command.renameShop.expectedVersion)
          else if (command.hasAddBasketItem())
            (
              command.addBasketItem.itemName,
              command.addBasketItem.expectedBasketVersion,
            ),
      ].map((sent) => (sent.$1, sent.$2.toInt()));
      expect(sent, [
        ('Milk', 1),
        ('Groceries', 2),
        ('Market', 1),
        ('Bakery', 2),
        ('Bread', 3),
      ]);
    },
  );

  group('a new item already knows its catalog item', () {
    Future<String> catalogIdOf(String basketId, String name) async =>
        (await replica.getBasket(basketId))!.items
            .firstWhere((item) => item.name == name)
            .canonicalItemId;

    test('from the picked suggestion', () async {
      final basket = await commands.createBasket('Weekly', deviceId: device);
      await commands.addBasketItem(
        basketId: basket,
        name: 'Milk',
        canonicalItemId: 'catalog-milk',
        deviceId: device,
      );

      expect(await catalogIdOf(basket, 'Milk'), 'catalog-milk');
    });

    test('from another entry with the same name on the device', () async {
      final weekly = await commands.createBasket('Weekly', deviceId: device);
      final party = await commands.createBasket('Party', deviceId: device);
      await commands.addBasketItem(
        basketId: weekly,
        name: 'Hafer  Milch',
        deviceId: device,
      );
      final db = await database.database;
      await db.update('basket_items', {'canonical_item_id': 'catalog-oat'});

      await commands.addBasketItem(
        basketId: party,
        name: ' hafer milch',
        deviceId: device,
      );
      await commands.addBasketItem(
        basketId: party,
        name: 'Kerzen',
        deviceId: device,
      );

      expect(await catalogIdOf(party, 'hafer milch'), 'catalog-oat');
      expect(
        await catalogIdOf(party, 'Kerzen'),
        '',
        reason: 'an unknown name waits for the server',
      );
    });

    test('so it is sorted before the next sync', () async {
      final basket = await commands.createBasket('Weekly', deviceId: device);
      await commands.addBasketItem(
        basketId: basket,
        name: 'Bread',
        canonicalItemId: 'catalog-bread',
        deviceId: device,
      );
      await commands.addBasketItem(
        basketId: basket,
        name: 'Milk',
        canonicalItemId: 'catalog-milk',
        deviceId: device,
      );
      final items = (await replica.getBasket(basket))!.items;

      expect(
        applyShopOrder(items, [
          'catalog-milk',
          'catalog-bread',
        ]).map((item) => item.name),
        ['Milk', 'Bread'],
      );
      expect(countInShopOrder(items, ['catalog-milk', 'catalog-bread']), 2);
    });
  });

  group('recently removed', () {
    Future<List<RemovedItem>> removedFrom(String basketId) async =>
        recentlyRemoved(await database.database, basketId);

    test('remembers what was ticked off or deleted, newest first', () async {
      final basket = await commands.createBasket('Weekly', deviceId: device);
      final shop = await commands.createShop('Corner', deviceId: device);
      final milk = await commands.addBasketItem(
        basketId: basket,
        name: 'Milk',
        amount: '2',
        canonicalItemId: 'catalog-milk',
        deviceId: device,
      );
      final candles = await commands.addBasketItem(
        basketId: basket,
        name: 'Candles',
        deviceId: device,
      );

      await commands.consumeBasketItem(
        basketId: basket,
        basketItemId: milk,
        shopId: shop,
        deviceId: device,
      );
      await commands.removeBasketItem(
        basketId: basket,
        basketItemId: candles,
        deviceId: device,
      );

      final removed = await removedFrom(basket);
      expect(removed.map((item) => (item.name, item.reason)), [
        ('Candles', RemovalReason.deleted),
        ('Milk', RemovalReason.consumed),
      ]);
      expect(removed.last.amount, '2');
      expect(removed.last.canonicalItemId, 'catalog-milk');
    });

    test('keeps only the last ten of the last half hour per list', () async {
      final weekly = await commands.createBasket('Weekly', deviceId: device);
      final party = await commands.createBasket('Party', deviceId: device);
      final db = await database.database;
      final now = DateTime.now();
      await recordRemoval(
        db,
        {'basket_id': weekly, 'name': 'Old'},
        RemovalReason.deleted,
        removedAt: now.subtract(removedItemsWindow),
      );
      await recordRemoval(db, {
        'basket_id': party,
        'name': 'Cake',
      }, RemovalReason.deleted);
      for (var i = 0; i < 12; i++) {
        await recordRemoval(
          db,
          {'basket_id': weekly, 'name': 'Item $i'},
          RemovalReason.deleted,
          removedAt: now.add(Duration(seconds: i)),
        );
      }

      final removed = await removedFrom(weekly);
      expect(removed, hasLength(removedItemsKept));
      expect(removed.first.name, 'Item 11');
      expect(removed.map((item) => item.name), isNot(contains('Old')));
      expect((await removedFrom(party)).single.name, 'Cake');
      expect(
        await db.query('removed_items', where: "name = 'Old'"),
        isEmpty,
        reason: 'expired entries are deleted, not just hidden',
      );
    });

    test('putting an item back adds it as before and forgets it', () async {
      final basket = await commands.createBasket('Weekly', deviceId: device);
      final milk = await commands.addBasketItem(
        basketId: basket,
        name: 'Milk',
        amount: '2',
        canonicalItemId: 'catalog-milk',
        deviceId: device,
      );
      await commands.removeBasketItem(
        basketId: basket,
        basketItemId: milk,
        deviceId: device,
      );

      await commands.restoreRemovedItem(
        (await removedFrom(basket)).single,
        deviceId: device,
      );

      final items = (await replica.getBasket(basket))!.items;
      expect(items.map((item) => (item.name, item.amount)), [('Milk', '2')]);
      expect(items.single.canonicalItemId, 'catalog-milk');
      expect(await removedFrom(basket), isEmpty);
      expect((await outbox()).last.hasAddBasketItem(), isTrue);
    });

    test('putting the same item back twice adds it once', () async {
      final basket = await commands.createBasket('Weekly', deviceId: device);
      final milk = await commands.addBasketItem(
        basketId: basket,
        name: 'Milk',
        deviceId: device,
      );
      await commands.removeBasketItem(
        basketId: basket,
        basketItemId: milk,
        deviceId: device,
      );
      final removed = (await removedFrom(basket)).single;

      await Future.wait([
        commands.restoreRemovedItem(removed, deviceId: device),
        commands.restoreRemovedItem(removed, deviceId: device),
      ]);

      expect((await replica.getBasket(basket))!.items, hasLength(1));
    });

    test('buying a recommendation adds and buys it at once', () async {
      final basket = await commands.createBasket('Weekly', deviceId: device);

      await commands.buyBasketItem(
        basketId: basket,
        name: 'Eggs',
        canonicalItemId: 'catalog-eggs',
        shopId: 'market',
        deviceId: device,
      );

      expect((await replica.getBasket(basket))!.items, isEmpty);
      final queued = (await outbox()).skip(1).toList();
      expect(queued.map((command) => command.whichCommand().name), [
        'addBasketItem',
        'consumeBasketItem',
      ]);
      expect(
        queued.last.consumeBasketItem.basketItemId,
        queued.first.addBasketItem.basketItemId,
      );
      expect((await removedFrom(basket)).single.reason, RemovalReason.consumed);
    });
  });

  group('moving', () {
    Future<List<(String, String, String)>> entries(String basketId) async => [
      for (final item in (await replica.getBasket(basketId))!.items)
        (item.itemId, item.name, item.amount),
    ];

    test('takes entries out of the source and adds them to the target under a '
        'new id, one command each', () async {
      final weekly = await commands.createBasket('Weekly', deviceId: device);
      final party = await commands.createBasket('Party', deviceId: device);
      final milk = await commands.addBasketItem(
        basketId: weekly,
        name: 'Milk',
        amount: '1l',
        canonicalItemId: 'catalog-milk',
        deviceId: device,
      );
      final bread = await commands.addBasketItem(
        basketId: weekly,
        name: 'Bread',
        deviceId: device,
      );

      await commands.moveBasketItems(
        sourceBasketId: weekly,
        basketItemIds: [milk, bread],
        targetBasketId: party,
        deviceId: device,
      );

      expect(await entries(weekly), isEmpty);
      final moves = [
        for (final command in await outbox())
          if (command.hasMoveBasketItem()) command.moveBasketItem,
      ];
      expect(moves.map((move) => move.basketItemId), [milk, bread]);
      expect(
        moves.map(
          (move) => (
            move.expectedSourceVersion.toInt(),
            move.expectedTargetVersion.toInt(),
          ),
        ),
        [(3, 1), (4, 2)],
      );
      expect(await entries(party), [
        (moves[0].targetBasketItemId, 'Milk', '1l'),
        (moves[1].targetBasketItemId, 'Bread', ''),
      ]);
      expect(
        (await replica.getBasket(party))!.items.first.canonicalItemId,
        'catalog-milk',
      );
      expect(
        await recentlyRemoved(await database.database, weekly),
        isEmpty,
        reason: 'a move is no removal',
      );
    });

    test('merges into an entry of the same name, where the moved amount wins '
        'unless it is empty', () async {
      for (final (moved, existing, merged) in [
        ('2l', '1l', '2l'),
        ('2l', '', '2l'),
        ('', '1l', '1l'),
      ]) {
        final weekly = await commands.createBasket('Weekly', deviceId: device);
        final party = await commands.createBasket('Party', deviceId: device);
        final kept = await commands.addBasketItem(
          basketId: party,
          name: 'Milk',
          amount: existing,
          deviceId: device,
        );
        final milk = await commands.addBasketItem(
          basketId: weekly,
          name: 'milk',
          amount: moved,
          deviceId: device,
        );

        await commands.moveBasketItems(
          sourceBasketId: weekly,
          basketItemIds: [milk],
          targetBasketId: party,
          deviceId: device,
        );

        expect(await entries(weekly), isEmpty);
        expect(await entries(party), [(kept, 'Milk', merged)]);
      }
    });

    test('skips what is no longer in the source', () async {
      final weekly = await commands.createBasket('Weekly', deviceId: device);
      final party = await commands.createBasket('Party', deviceId: device);

      await commands.moveBasketItems(
        sourceBasketId: weekly,
        basketItemIds: ['gone'],
        targetBasketId: party,
        deviceId: device,
      );

      expect((await outbox()).where((c) => c.hasMoveBasketItem()), isEmpty);
    });
  });

  test('deleting skips entries that are gone already', () async {
    final weekly = await commands.createBasket('Weekly', deviceId: device);
    final milk = await commands.addBasketItem(
      basketId: weekly,
      name: 'Milk',
      deviceId: device,
    );

    await commands.removeBasketItems(
      basketId: weekly,
      basketItemIds: ['gone', milk],
      deviceId: device,
    );

    final removals = [
      for (final command in await outbox())
        if (command.hasRemoveBasketItem()) command.removeBasketItem,
    ];
    expect(
      removals.map((r) => (r.basketItemId, r.expectedBasketVersion.toInt())),
      [(milk, 2)],
    );
  });

  test('deleting several entries queues a removal for each and remembers '
      'them', () async {
    final weekly = await commands.createBasket('Weekly', deviceId: device);
    final milk = await commands.addBasketItem(
      basketId: weekly,
      name: 'Milk',
      deviceId: device,
    );
    final bread = await commands.addBasketItem(
      basketId: weekly,
      name: 'Bread',
      deviceId: device,
    );

    await commands.removeBasketItems(
      basketId: weekly,
      basketItemIds: [milk, bread],
      deviceId: device,
    );

    expect((await replica.getBasket(weekly))!.items, isEmpty);
    final removals = [
      for (final command in await outbox())
        if (command.hasRemoveBasketItem()) command.removeBasketItem,
    ];
    expect(
      removals.map((r) => (r.basketItemId, r.expectedBasketVersion.toInt())),
      [(milk, 3), (bread, 4)],
    );
    expect(
      await recentlyRemoved(await database.database, weekly),
      hasLength(2),
    );
  });
}
