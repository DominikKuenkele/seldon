import 'package:flutter_test/flutter_test.dart';
import 'package:seldon/generated/seldon_sync.pb.dart';
import 'package:seldon/models/shop_metadata.dart';
import 'package:seldon/services/database.dart';
import 'package:seldon/services/local_command_repository.dart';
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
}
