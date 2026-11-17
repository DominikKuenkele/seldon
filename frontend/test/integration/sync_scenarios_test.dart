import 'package:flutter_test/flutter_test.dart';
import 'package:seldon/models/shop_metadata.dart';

import '../support/faulty_client.dart';
import 'harness.dart';

final _devices = <Device>[];

Future<(User, Device)> registered(String name) async {
  final (user, device) = await User.register(name);
  _devices.add(device);
  return (user, device);
}

Future<Device> secondDevice(User user) async {
  final device = await user.addDevice();
  _devices.add(device);
  return device;
}

Future<void> settleAll(List<Device> devices) async {
  // Twice: a device can only pull what others pushed before its own sync.
  for (var round = 0; round < 2; round++) {
    for (final device in devices) {
      await device.settle();
    }
  }
}

void main() {
  if (backendUrl == null) {
    test('sync scenarios', () {}, skip: 'needs BACKEND_URL; run task test:e2e');
    return;
  }

  tearDown(() {
    for (final device in _devices) {
      device.sync.dispose();
    }
    _devices.clear();
  });

  group('same user, several devices', () {
    test('offline edits to one basket on two devices are both kept', () async {
      final (user, phone) = await registered('merge');
      final tablet = await secondDevice(user);
      final basket = await phone.createBasket('Weekly');
      await phone.addItem(basket, 'Milk');
      await settleAll([phone, tablet]);

      phone.goOffline();
      tablet.goOffline();
      await phone.addItem(basket, 'Bread');
      await tablet.addItem(basket, 'Eggs');
      await tablet.removeItem(basket, 'Milk');
      phone.goOnline();
      tablet.goOnline();
      await settleAll([phone, tablet]);

      for (final device in [phone, tablet]) {
        expect(
          await device.itemsOf(basket),
          unorderedEquals(['Bread', 'Eggs']),
        );
        expect(await device.pendingCommands(), 0);
      }
    });

    test('the same item added offline on two devices ends up once, without a retry loop', () async {
      final (user, phone) = await registered('duplicate');
      final tablet = await secondDevice(user);
      final basket = await phone.createBasket('Weekly');
      await settleAll([phone, tablet]);

      phone.goOffline();
      tablet.goOffline();
      await phone.addItem(basket, 'Milk');
      await tablet.addItem(basket, 'milk');
      phone.goOnline();
      tablet.goOnline();
      await settleAll([phone, tablet]);

      for (final device in [phone, tablet]) {
        expect(await device.itemsOf(basket), hasLength(1));
        expect(await device.pendingCommands(), 0);
      }
    });

    test('items moved offline while the target changed arrive once, merged, '
        'and nowhere count as removed', () async {
      final (user, phone) = await registered('move');
      final tablet = await secondDevice(user);
      final weekly = await phone.createBasket('Weekly');
      final party = await phone.createBasket('Party');
      await phone.addItem(weekly, 'Milk', amount: '1l');
      await phone.addItem(weekly, 'Bread');
      await settleAll([phone, tablet]);

      phone.goOffline();
      tablet.goOffline();
      await phone.moveItems(weekly, ['Milk', 'Bread'], party);
      await tablet.addItem(party, 'milk', amount: '2l');
      await tablet.addItem(party, 'Eggs');
      phone.goOnline();
      tablet.goOnline();
      await settleAll([phone, tablet]);

      for (final device in [phone, tablet]) {
        expect(await device.itemsOf(weekly), isEmpty);
        final amounts = await device.amountsOf(party);
        expect(
          {
            for (final MapEntry(:key, :value) in amounts.entries)
              key.toLowerCase(): value,
          },
          {'milk': '1l', 'bread': '', 'eggs': ''},
        );
        expect(await device.recentlyRemovedFrom(weekly), isEmpty);
        expect(await device.pendingCommands(), 0);
      }
    });

    test('offline edits to a basket deleted meanwhile are dropped', () async {
      final (user, phone) = await registered('deleted');
      final tablet = await secondDevice(user);
      final basket = await phone.createBasket('Party');
      await settleAll([phone, tablet]);

      tablet.goOffline();
      await tablet.addItem(basket, 'Chips');
      await phone.deleteBasket(basket);
      await phone.settle();
      tablet.goOnline();
      await settleAll([phone, tablet]);

      expect(await phone.itemsOf(basket), isNull);
      expect(await tablet.itemsOf(basket), isNull);
      expect(await tablet.pendingCommands(), 0);
    });

    test('amounts set offline reach the other device', () async {
      final (user, phone) = await registered('amounts');
      final tablet = await secondDevice(user);
      final basket = await phone.createBasket('Weekly');
      await phone.addItem(basket, 'Milk');
      await settleAll([phone, tablet]);

      phone.goOffline();
      await phone.addItem(basket, 'Flour', amount: '500g');
      await phone.setAmount(basket, 'Milk', '2');
      phone.goOnline();
      await settleAll([phone, tablet]);

      for (final device in [phone, tablet]) {
        expect(await device.amountsOf(basket), {'Milk': '2', 'Flour': '500g'});
        expect(await device.pendingCommands(), 0);
      }
    });

    test(
      'amounts changed offline on two devices end up as the last one pushed',
      () async {
        final (user, phone) = await registered('amount-conflict');
        final tablet = await secondDevice(user);
        final basket = await phone.createBasket('Weekly');
        await phone.addItem(basket, 'Milk', amount: '1');
        await settleAll([phone, tablet]);

        phone.goOffline();
        tablet.goOffline();
        await phone.setAmount(basket, 'Milk', '2');
        await tablet.setAmount(basket, 'Milk', '3');
        phone.goOnline();
        await phone.settle();
        tablet.goOnline();
        await settleAll([tablet, phone]);

        for (final device in [phone, tablet]) {
          expect(await device.amountsOf(basket), {'Milk': '3'});
          expect(await device.pendingCommands(), 0);
        }
      },
    );

    test(
      'consuming offline an item that another device removed keeps it gone',
      () async {
        final (user, phone) = await registered('consume');
        final tablet = await secondDevice(user);
        final basket = await phone.createBasket('Weekly');
        final shop = await phone.createShop('Corner');
        await phone.addItem(basket, 'Milk');
        await phone.addItem(basket, 'Bread');
        await settleAll([phone, tablet]);

        phone.goOffline();
        await phone.consume(basket, 'Milk', shop);
        await tablet.removeItem(basket, 'Milk');
        await tablet.settle();
        phone.goOnline();
        await settleAll([phone, tablet]);

        for (final device in [phone, tablet]) {
          expect(await device.itemsOf(basket), ['Bread']);
          expect(await device.pendingCommands(), 0);
        }
      },
    );
  });

  group('guests', () {
    test('a guest who signs up keeps their lists', () async {
      final phone = await Device.installed();
      _devices.add(phone);
      await phone.startAsGuest();
      final basket = await phone.createBasket('Weekly');
      await phone.addItem(basket, 'Milk');
      await phone.settle();

      final user = User.newUser('upgrade');
      await phone.signUp(user);
      final tablet = await secondDevice(user);
      await settleAll([phone, tablet]);

      expect(await phone.itemsOf(basket), ['Milk']);
      expect(await tablet.itemsOf(basket), ['Milk']);
    });

    test(
      'a guest logging into an existing account brings queued edits along',
      () async {
        final (alice, alicePhone) = await registered('alice');
        final ownBasket = await alicePhone.createBasket('Weekly');
        await alicePhone.settle();
        final tablet = await Device.installed();
        _devices.add(tablet);
        await tablet.startAsGuest();
        final guestBasket = await tablet.createBasket('Party');
        await tablet.settle();

        tablet.goOffline();
        await tablet.addItem(guestBasket, 'Chips');
        await tablet.signIn(alice);
        tablet.goOnline();
        await settleAll([alicePhone, tablet]);

        for (final device in [alicePhone, tablet]) {
          expect(await device.itemsOf(guestBasket), ['Chips']);
          expect(await device.itemsOf(ownBasket), isEmpty);
        }
      },
    );
  });

  group('app restarts', () {
    test(
      'changes queued when the app died mid-push still reach the server',
      () async {
        final (user, phone) = await registered('killed');
        final tablet = await secondDevice(user);
        final basket = await phone.createBasket('Weekly');
        await settleAll([phone, tablet]);

        phone.goOffline();
        await phone.addItem(basket, 'Milk');
        final db = await phone.database.database;
        await db.update('outbox_commands', {
          'state': 'in_flight',
        }, where: "state = 'pending'");
        phone.goOnline();
        await phone.restartApp();
        await settleAll([phone, tablet]);

        expect(await tablet.itemsOf(basket), ['Milk']);
      },
    );
  });

  group('several users', () {
    test('members of a shared basket see each other’s offline edits', () async {
      final (alice, alicePhone) = await registered('alice');
      final aliceTablet = await secondDevice(alice);
      final (bob, bobPhone) = await registered('bob');
      final basket = await alicePhone.createBasket('Family');
      await alicePhone.addItem(basket, 'Milk');
      await alicePhone.settle();
      await alicePhone.share('baskets', basket, bob);
      await settleAll([alicePhone, aliceTablet, bobPhone]);

      alicePhone.goOffline();
      bobPhone.goOffline();
      await alicePhone.addItem(basket, 'Bread');
      await bobPhone.addItem(basket, 'Coffee');
      await bobPhone.removeItem(basket, 'Milk');
      alicePhone.goOnline();
      bobPhone.goOnline();
      await settleAll([alicePhone, aliceTablet, bobPhone]);

      for (final device in [alicePhone, aliceTablet, bobPhone]) {
        expect(
          await device.itemsOf(basket),
          unorderedEquals(['Bread', 'Coffee']),
        );
      }
    });

    test('renames reach every member, and offline renames end up as the last one pushed', () async {
      final (alice, alicePhone) = await registered('alice');
      final aliceTablet = await secondDevice(alice);
      final (bob, bobPhone) = await registered('bob');
      final basket = await alicePhone.createBasket('Family');
      final shop = await alicePhone.createShop('Corner');
      await alicePhone.addItem(basket, 'Milk');
      await alicePhone.settle();
      await alicePhone.share('baskets', basket, bob);
      await alicePhone.share('shops', shop, bob);
      await settleAll([alicePhone, aliceTablet, bobPhone]);

      await bobPhone.renameShop(shop, 'Market');
      alicePhone.goOffline();
      bobPhone.goOffline();
      await alicePhone.renameBasket(basket, 'Weekly');
      await bobPhone.renameBasket(basket, 'Groceries');
      alicePhone.goOnline();
      await alicePhone.settle();
      bobPhone.goOnline();
      await settleAll([bobPhone, alicePhone, aliceTablet]);

      for (final device in [alicePhone, aliceTablet, bobPhone]) {
        expect(await device.basketName(basket), 'Groceries');
        expect(await device.shopName(shop), 'Market');
        expect(await device.itemsOf(basket), ['Milk']);
        expect(await device.pendingCommands(), 0);
      }
    });

    test(
      'a shop location reaches every member and can be removed again',
      () async {
        final (alice, alicePhone) = await registered('alice');
        final aliceTablet = await secondDevice(alice);
        final (bob, bobPhone) = await registered('bob');
        final shop = await alicePhone.createShop('Corner');
        await alicePhone.settle();
        await alicePhone.share('shops', shop, bob);
        await settleAll([alicePhone, aliceTablet, bobPhone]);

        await alicePhone.setShopLocation(shop, const GeoPoint(52.52, 13.405));
        await settleAll([alicePhone, aliceTablet, bobPhone]);
        for (final device in [alicePhone, aliceTablet, bobPhone]) {
          expect(
            await device.shopLocation(shop),
            const GeoPoint(52.52, 13.405),
          );
        }

        await bobPhone.setShopLocation(shop, null);
        await settleAll([bobPhone, alicePhone, aliceTablet]);
        for (final device in [alicePhone, aliceTablet, bobPhone]) {
          expect(await device.shopLocation(shop), isNull);
          expect(await device.pendingCommands(), 0);
        }
      },
    );

    test(
      'a member removed while offline loses the basket and their queued edits',
      () async {
        final (_, alicePhone) = await registered('alice');
        final (bob, bobPhone) = await registered('bob');
        final basket = await alicePhone.createBasket('Family');
        await alicePhone.addItem(basket, 'Milk');
        await alicePhone.settle();
        await alicePhone.share('baskets', basket, bob);
        await bobPhone.settle();

        bobPhone.goOffline();
        await bobPhone.addItem(basket, 'Candy');
        await alicePhone.removeMember('baskets', basket, bob);
        bobPhone.goOnline();
        await settleAll([alicePhone, bobPhone]);

        expect(await bobPhone.itemsOf(basket), isNull);
        expect(await bobPhone.pendingCommands(), 0);
        expect(await alicePhone.itemsOf(basket), ['Milk']);
      },
    );

    test('leaving and being re-invited restores the basket with its current contents', () async {
      final (_, alicePhone) = await registered('alice');
      final (bob, bobPhone) = await registered('bob');
      final basket = await alicePhone.createBasket('Family');
      await alicePhone.settle();
      await alicePhone.share('baskets', basket, bob);
      await bobPhone.settle();

      await bobPhone.removeMember('baskets', basket, bob);
      await bobPhone.settle();
      expect(await bobPhone.itemsOf(basket), isNull);

      await alicePhone.addItem(basket, 'Milk');
      await alicePhone.settle();
      await alicePhone.share('baskets', basket, bob);
      await bobPhone.settle();

      expect(await bobPhone.itemsOf(basket), ['Milk']);
    });

    test(
      'a shared shop learns one order from both members shopping in parallel',
      () async {
        final (_, alicePhone) = await registered('alice');
        final (bob, bobPhone) = await registered('bob');
        final shop = await alicePhone.createShop('Market');
        final solo = await alicePhone.createBasket('Solo');
        final basket = await alicePhone.createBasket('Family');
        for (final item in ['Bread', 'Cheese']) {
          await alicePhone.addItem(solo, item);
        }
        for (final item in ['Apples', 'Bread', 'Cheese', 'Dates']) {
          await alicePhone.addItem(basket, item);
        }
        await alicePhone.settle();
        await alicePhone.consume(solo, 'Bread', shop);
        await alicePhone.consume(solo, 'Cheese', shop);
        await alicePhone.settle();
        await alicePhone.share('shops', shop, bob);
        await alicePhone.share('baskets', basket, bob);
        await settleAll([alicePhone, bobPhone]);

        final ids = {
          for (final item in (await alicePhone.replica.getBasket(
            basket,
          ))!.items)
            item.name: item.canonicalItemId,
        };
        // Alice takes one half of the store, Bob the other, interleaved.
        for (final (device, item) in [
          (bobPhone, 'Cheese'),
          (alicePhone, 'Apples'),
          (bobPhone, 'Dates'),
          (alicePhone, 'Bread'),
        ]) {
          await device.settle();
          await device.consume(basket, item, shop);
          await device.settle();
        }
        await settleAll([alicePhone, bobPhone]);

        final order = await alicePhone.shopOrder(shop);
        expect(await bobPhone.shopOrder(shop), order);
        expect(
          order,
          ['Apples', 'Bread', 'Cheese', 'Dates'].map((item) => ids[item]),
        );
      },
    );
  });

  group('unreliable network', () {
    final pushFaults = {
      'never reaches the server': Unreachable.new,
      'loses its response': ResponseLost.new,
      'gets a server error': () => ServerAnswers(500),
      'gets a garbled response': GarbledResponse.new,
    };
    for (final MapEntry(key: failure, value: fault) in pushFaults.entries) {
      test('a push that $failure is delivered later, exactly once', () async {
        final (user, phone) = await registered('push-fault');
        final tablet = await secondDevice(user);
        final basket = await phone.createBasket('Weekly');
        await phone.addItem(basket, 'Milk');
        await phone.addItem(basket, 'Bread');

        phone.network.failNext('/api/sync', fault());
        expect(await phone.sync.sync(force: true), isFalse);
        expect(await phone.outboxStates(), everyElement('pending'));

        await settleAll([phone, tablet]);
        expect(await tablet.itemsOf(basket), ['Milk', 'Bread']);
        expect(await phone.outboxStates(), everyElement('acknowledged'));
      });
    }

    final pullFaults = {
      'never reaches the server': Unreachable.new,
      'gets a server error': () => ServerAnswers(500),
      'gets a garbled response': GarbledResponse.new,
    };
    for (final MapEntry(key: failure, value: fault) in pullFaults.entries) {
      test('a pull that $failure changes nothing and is retried', () async {
        final (user, phone) = await registered('pull-fault');
        final tablet = await secondDevice(user);
        await tablet.settle();
        final cursor = await tablet.serverCursor();
        final basket = await phone.createBasket('Weekly');
        await phone.addItem(basket, 'Milk');
        await phone.settle();

        tablet.network.failNext('/api/sync/changes', fault());
        expect(await tablet.sync.sync(force: true), isFalse);
        expect(await tablet.serverCursor(), cursor);
        expect(await tablet.itemsOf(basket), isNull);

        await tablet.settle();
        expect(await tablet.itemsOf(basket), ['Milk']);
      });
    }

    test('an edit made during a sync is pushed right after it', () async {
      final (user, phone) = await registered('coalesce');
      final tablet = await secondDevice(user);
      final basket = await phone.createBasket('Weekly');
      await phone.addItem(basket, 'Milk');
      final held = Held();
      phone.network.failNext('/api/sync', held);

      final running = phone.sync.sync(force: true);
      await held.reached;
      await phone.addItem(basket, 'Bread');
      expect(await phone.sync.sync(force: true), isFalse);
      expect(await phone.sync.sync(force: true), isFalse);
      held.release();
      await running;
      Future<bool> busy() async =>
          await phone.pendingCommands() > 0 ||
          (await phone.sync.getSyncStatus()).isSyncing;
      for (var wait = 0; wait < 40 && await busy(); wait++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }

      expect(await phone.pendingCommands(), 0);
      expect(phone.network.maxConcurrentRequests, 1);
      await tablet.settle();
      expect(await tablet.itemsOf(basket), ['Milk', 'Bread']);
    });

    test('a password reset elsewhere signs this device out without losing its changes', () async {
      final (user, phone) = await registered('reset');
      final basket = await phone.createBasket('Weekly');
      await phone.settle();
      final laptop = await Device.installed();
      _devices.add(laptop);

      await laptop.resetPassword(user, 'a brand new passphrase');
      await phone.addItem(basket, 'Milk');
      await phone.sync.sync(force: true);

      expect(await phone.auth.needsSignInAgain(), isTrue);
      expect(await phone.pendingCommands(), 1);
    });

    test(
      'changes survive a rejected session and sync after signing in again',
      () async {
        final (user, phone) = await registered('expired');
        final tablet = await secondDevice(user);
        final basket = await phone.createBasket('Weekly');
        await phone.settle();
        await phone.addItem(basket, 'Milk');

        phone.network.failNext('/api/sync', ServerAnswers(401));
        expect(await phone.sync.sync(force: true), isFalse);
        expect(await phone.auth.needsSignInAgain(), isTrue);
        expect(await phone.pendingCommands(), 1);
        expect(
          await phone.sync.sync(force: true),
          isFalse,
          reason: 'no silent guest while the account waits for its owner',
        );

        await phone.signIn(user);
        await settleAll([phone, tablet]);
        expect(await tablet.itemsOf(basket), ['Milk']);
      },
    );
  });

  group('accounts', () {
    test('deleting an account leaves shared baskets to the others and starts over as a guest', () async {
      final (alice, alicePhone) = await registered('alice');
      final (bob, bobPhone) = await registered('bob');
      final shared = await alicePhone.createBasket('Family');
      await alicePhone.addItem(shared, 'Milk');
      await alicePhone.settle();
      await alicePhone.share('baskets', shared, bob);
      await bobPhone.settle();
      expect(await bobPhone.memberCountOf(shared), 2);

      await alicePhone.deleteAccount(alice);
      await settleAll([alicePhone, bobPhone]);

      expect(await alicePhone.visibleBasketCount(), 0);
      expect(await alicePhone.auth.needsSignInAgain(), isFalse);
      expect((await alicePhone.auth.cachedProfile()).isGuest, isTrue);
      expect(await bobPhone.itemsOf(shared), ['Milk']);
      expect(await bobPhone.memberCountOf(shared), 1);
    });

    test('an email change signs the other devices out, and they sign back in with the new address', () async {
      final (user, phone) = await registered('mover');
      final tablet = await secondDevice(user);
      final basket = await phone.createBasket('Weekly');
      await settleAll([phone, tablet]);

      await phone.changeEmail(user, User.freshEmail('moved'));
      await tablet.addItem(basket, 'Milk');
      expect(await tablet.sync.sync(force: true), isFalse);
      expect(await tablet.auth.needsSignInAgain(), isTrue);
      expect(await tablet.pendingCommands(), 1);

      await tablet.signIn(user);
      await settleAll([phone, tablet]);
      expect(await phone.itemsOf(basket), ['Milk']);
    });
  });
}
