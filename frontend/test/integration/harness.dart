import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:seldon/models/removed_item.dart';
import 'package:seldon/models/shop_metadata.dart';
import 'package:seldon/services/auth_service.dart';
import 'package:seldon/services/database.dart';
import 'package:seldon/services/local_command_repository.dart';
import 'package:seldon/services/removed_items.dart';
import 'package:seldon/services/replica_repository.dart';
import 'package:seldon/services/server_config.dart';
import 'package:seldon/services/sync_service.dart';

import '../support/fakes.dart';
import '../support/faulty_client.dart';
import '../support/totp.dart';

/// Set by `task test:e2e`; the integration tests skip without it.
final String? backendUrl = switch (Platform.environment['BACKEND_URL']) {
  final url? => ServerConfig.apiUrlOf(url),
  null => null,
};

/// Set by `task test:e2e`: Mailpit's API, where the backend's emails land.
final String? mailUrl = Platform.environment['MAIL_URL'];

const password = 'secret password';

class User {
  User._(this.email);

  String email;
  final List<Device> devices = [];
  final List<String> _recoveryCodes = [];

  /// Registers a fresh account with a confirmed email and returns it with its
  /// first device.
  static Future<(User, Device)> register(String name) async {
    final (user, device) = (newUser(name), await Device._create());
    await device.signUp(user);
    return (user, device);
  }

  static User newUser(String name) => User._(freshEmail(name));

  static String freshEmail(String name) {
    final suffix = Random().nextInt(1 << 32).toRadixString(16);
    return '$name-$suffix@e2e.test';
  }

  Future<Device> addDevice() async {
    final device = await Device._create();
    await device.signIn(this);
    return device;
  }

  /// Every sign-in on another device spends one, as TOTP codes can't be
  /// reused within their 30 seconds.
  String _nextRecoveryCode() => _recoveryCodes.removeAt(0);
}

/// One installation of the app: its own local database, outbox and sync engine.
class Device {
  Device._(this.database, this.auth, this.online, this.network, this.sync)
    : commands = LocalCommandRepository(database: database),
      replica = ReplicaRepository(database: database);

  User? user;
  final DatabaseService database;
  final AuthService auth;
  final FakeOnlineStatus online;
  final FaultyClient network;
  SyncService sync;
  final LocalCommandRepository commands;
  final ReplicaRepository replica;
  final String deviceId = 'e2e-${Random().nextInt(1 << 32)}';

  /// A fresh installation that isn't signed in yet.
  static Future<Device> installed() => _create();

  static Future<Device> _create() async {
    final database = newInMemoryDatabase();
    final auth = AuthService(
      baseUrl: backendUrl!,
      storage: InMemoryKeyValueStore(),
      database: database,
    );
    final online = FakeOnlineStatus();
    final network = FaultyClient();
    final device = Device._(
      database,
      auth,
      online,
      network,
      _newSyncEngine(database, auth, online, network),
    );
    return device;
  }

  static SyncService _newSyncEngine(
    DatabaseService database,
    AuthService auth,
    FakeOnlineStatus online,
    FaultyClient network,
  ) => SyncService.withDependencies(
    database: database,
    auth: auth,
    connectivity: online,
    baseUrl: backendUrl!,
    client: network,
  );

  Future<void> startAsGuest() => auth.startGuest();

  Future<void> signUp(User newUser) async {
    final registration = await auth.startRegistration(newUser.email);
    await auth.confirmRegistrationEmail(
      registration,
      await _emailedCode(newUser.email),
      password,
    );
    final setup = await auth.startRegistrationAuthenticator(registration);
    newUser._recoveryCodes.addAll(
      await auth.confirmRegistration(
        setup.registrationId,
        totpCode(setup.secret),
      ),
    );
    _belongsTo(newUser);
  }

  Future<void> signIn(User existing) async {
    final challenge = await auth.login(existing.email, password);
    await auth.confirmLogin(challenge, existing._nextRecoveryCode());
    _belongsTo(existing);
  }

  Future<void> resetPassword(User existing, String newPassword) async {
    final resetId = await auth.startPasswordReset(existing.email);
    await auth.completePasswordReset(
      resetId: resetId,
      emailCode: await _emailedCode(existing.email),
      secondFactor: existing._nextRecoveryCode(),
      newPassword: newPassword,
    );
    _belongsTo(existing);
  }

  Future<void> changeEmail(User owner, String newEmail) async {
    final changeId = await auth.startEmailChange(
      _passwordProof(owner),
      newEmail,
    );
    await auth.confirmEmailChange(changeId, await _emailedCode(newEmail));
    owner.email = newEmail;
  }

  Future<void> deleteAccount(User owner) async {
    await auth.deleteAccount(_passwordProof(owner));
    user = null;
    owner.devices.remove(this);
  }

  Map<String, dynamic> _passwordProof(User owner) => {
    'password': password,
    'code': owner._nextRecoveryCode(),
  };

  void _belongsTo(User owner) {
    user = owner;
    owner.devices.add(this);
  }

  static Future<String> _emailedCode(String email) async {
    for (var attempt = 0; attempt < 50; attempt++) {
      final response = await http.get(
        Uri.parse('$mailUrl/api/v1/search')
            .replace(queryParameters: {'query': 'to:"$email"'}),
      );
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final messages = (body['messages'] as List?) ?? [];
      if (messages.isNotEmpty) {
        final message = messages.first as Map<String, dynamic>;
        final subject = message['Subject'] as String;
        return RegExp(r'\d{6}').firstMatch(subject)!.group(0)!;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    throw StateError('no confirmation email for $email');
  }

  void goOffline() => online.isOnline = false;
  void goOnline() => online.isOnline = true;

  /// Like the app being killed and started again: the local database
  /// survives, the sync engine's in-memory state doesn't.
  Future<void> restartApp() async {
    sync.dispose();
    sync = _newSyncEngine(database, auth, online, network);
    await sync.initialize();
  }

  /// Syncs until the outbox is drained and nothing is left to retry, as the
  /// app's own sync triggers eventually would.
  Future<void> settle() async {
    for (var attempt = 0; attempt < 20; attempt++) {
      final synced = await sync.sync(force: true);
      if (synced && await pendingCommands() == 0) return;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    throw StateError('${user?.email ?? 'guest'}/$deviceId did not settle');
  }

  Future<int> pendingCommands() async {
    final db = await database.database;
    final rows = await db.rawQuery(
      "SELECT COUNT(*) AS n FROM outbox_commands WHERE state IN ('pending', 'in_flight')",
    );
    return rows.first['n'] as int;
  }

  Future<int> serverCursor() async {
    final db = await database.database;
    final rows = await db.query('sync_state', where: "key = 'server_cursor'");
    return rows.isEmpty ? 0 : rows.first['value'] as int;
  }

  Future<List<String>> outboxStates() async {
    final db = await database.database;
    final rows = await db.query('outbox_commands', columns: ['state']);
    return rows.map((row) => row['state'] as String).toList();
  }

  Future<String> createBasket(String name) =>
      commands.createBasket(name, deviceId: deviceId);

  Future<String> createShop(String name) =>
      commands.createShop(name, deviceId: deviceId);

  Future<String> addItem(String basketId, String name, {String amount = ''}) =>
      commands.addBasketItem(
        basketId: basketId,
        name: name,
        amount: amount,
        deviceId: deviceId,
      );

  Future<void> setAmount(
    String basketId,
    String itemName,
    String amount,
  ) async {
    await commands.setBasketItemAmount(
      basketId: basketId,
      basketItemId: await _itemId(basketId, itemName),
      amount: amount,
      deviceId: deviceId,
    );
  }

  Future<void> renameBasket(String basketId, String name) =>
      commands.renameBasket(basketId: basketId, name: name, deviceId: deviceId);

  Future<void> renameShop(String shopId, String name) =>
      commands.renameShop(shopId: shopId, name: name, deviceId: deviceId);

  Future<void> setShopLocation(String shopId, GeoPoint? location) => commands
      .setShopLocation(shopId: shopId, location: location, deviceId: deviceId);

  Future<GeoPoint?> shopLocation(String shopId) async =>
      (await replica.listShops())
          .where((shop) => shop.id == shopId)
          .firstOrNull
          ?.location;

  Future<void> removeItem(String basketId, String itemName) async {
    await commands.removeBasketItem(
      basketId: basketId,
      basketItemId: await _itemId(basketId, itemName),
      deviceId: deviceId,
    );
  }

  Future<void> moveItems(
    String sourceBasketId,
    List<String> itemNames,
    String targetBasketId,
  ) async {
    await commands.moveBasketItems(
      sourceBasketId: sourceBasketId,
      basketItemIds: [
        for (final name in itemNames) await _itemId(sourceBasketId, name),
      ],
      targetBasketId: targetBasketId,
      deviceId: deviceId,
    );
  }

  Future<List<RemovedItem>> recentlyRemovedFrom(String basketId) async =>
      recentlyRemoved(await database.database, basketId);

  Future<void> consume(String basketId, String itemName, String shopId) async {
    await commands.consumeBasketItem(
      basketId: basketId,
      basketItemId: await _itemId(basketId, itemName),
      shopId: shopId,
      deviceId: deviceId,
    );
  }

  Future<void> deleteBasket(String basketId) =>
      commands.deleteBasket(basketId: basketId, deviceId: deviceId);

  Future<String> _itemId(String basketId, String itemName) async {
    final basket = await replica.getBasket(basketId);
    return basket!.items.firstWhere((item) => item.name == itemName).itemId;
  }

  /// Item names as this device currently shows them, or `null` if the basket
  /// isn't visible here.
  Future<List<String>?> itemsOf(String basketId) async {
    final visible = await replica.listBaskets();
    if (!visible.any((basket) => basket.id == basketId)) return null;
    final basket = await replica.getBasket(basketId);
    return basket!.items.map((item) => item.name).toList();
  }

  Future<Map<String, String>> amountsOf(String basketId) async {
    final basket = await replica.getBasket(basketId);
    return {for (final item in basket!.items) item.name: item.amount};
  }

  Future<String?> basketName(String basketId) async =>
      (await replica.listBaskets())
          .where((basket) => basket.id == basketId)
          .firstOrNull
          ?.name;

  Future<String?> shopName(String shopId) async => (await replica.listShops())
      .where((shop) => shop.id == shopId)
      .firstOrNull
      ?.name;

  Future<int?> memberCountOf(String basketId) async {
    final visible = await replica.listBaskets();
    return visible
        .where((basket) => basket.id == basketId)
        .firstOrNull
        ?.memberCount;
  }

  Future<int> visibleBasketCount() async =>
      (await replica.listBaskets()).length;

  Future<bool> seesShop(String shopId) async =>
      (await replica.listShops()).any((shop) => shop.id == shopId);

  Future<List<String>> shopOrder(String shopId) =>
      replica.shopItemOrder(shopId);

  Future<void> share(String collection, String id, User withUser) async {
    final response = await http.post(
      Uri.parse('$backendUrl/$collection/$id/members'),
      headers: await _headers(),
      body: jsonEncode({'email': withUser.email}),
    );
    _expectSuccess(response);
  }

  Future<void> removeMember(String collection, String id, User member) async {
    final list = await http.get(
      Uri.parse('$backendUrl/$collection/$id/members'),
      headers: await _headers(),
    );
    _expectSuccess(list);
    final members = (jsonDecode(list.body) as List)
        .cast<Map<String, dynamic>>();
    final userId = members.firstWhere(
      (m) => m['email'] == member.email,
    )['user_id'];
    final response = await http.delete(
      Uri.parse('$backendUrl/$collection/$id/members/$userId'),
      headers: await _headers(),
    );
    _expectSuccess(response);
  }

  Future<Map<String, String>> _headers() async => {
    'Content-Type': 'application/json',
    ...await auth.authHeaders(),
  };

  void _expectSuccess(http.Response response) {
    if (response.statusCode >= 300) {
      throw StateError('${response.statusCode}: ${response.body}');
    }
  }
}
