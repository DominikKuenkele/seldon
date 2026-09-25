import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:shopping/services/auth_service.dart';
import 'package:shopping/services/database.dart';
import 'package:shopping/services/local_command_repository.dart';
import 'package:shopping/services/replica_repository.dart';
import 'package:shopping/services/sync_service.dart';

import '../support/fakes.dart';
import '../support/faulty_client.dart';

/// Set by `task test:e2e`; the integration tests skip without it.
final String? backendUrl = Platform.environment['BACKEND_URL'];

const password = 'secret-password';

class User {
  User._(this.email);

  final String email;
  final List<Device> devices = [];

  /// Registers a fresh account and returns it with its first device.
  static Future<(User, Device)> register(String name) async {
    final suffix = Random().nextInt(1 << 32).toRadixString(16);
    final user = User._('$name-$suffix@e2e.test');
    final device = await Device._create(user);
    await device.auth.register(user.email, password);
    return (user, device);
  }

  Future<Device> addDevice() async {
    final device = await Device._create(this);
    await device.auth.login(email, password);
    return device;
  }
}

/// One installation of the app: its own local database, outbox and sync engine.
class Device {
  Device._(
    this.user,
    this.database,
    this.auth,
    this.online,
    this.network,
    this.sync,
  ) : commands = LocalCommandRepository(database: database),
      replica = ReplicaRepository(database: database);

  final User user;
  final DatabaseService database;
  final AuthService auth;
  final FakeOnlineStatus online;
  final FaultyClient network;
  SyncService sync;
  final LocalCommandRepository commands;
  final ReplicaRepository replica;
  final String deviceId = 'e2e-${Random().nextInt(1 << 32)}';

  static Future<Device> _create(User user) async {
    final database = newInMemoryDatabase();
    final auth = AuthService(
      baseUrl: backendUrl!,
      storage: InMemoryKeyValueStore(),
      database: database,
    );
    final online = FakeOnlineStatus();
    final network = FaultyClient();
    final device = Device._(
      user,
      database,
      auth,
      online,
      network,
      _newSyncEngine(database, auth, online, network),
    );
    user.devices.add(device);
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
    throw StateError('${user.email}/$deviceId did not settle');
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

  Future<String> addItem(String basketId, String name) => commands
      .addBasketItem(basketId: basketId, name: name, deviceId: deviceId);

  Future<void> removeItem(String basketId, String itemName) async {
    await commands.removeBasketItem(
      basketId: basketId,
      basketItemId: await _itemId(basketId, itemName),
      deviceId: deviceId,
    );
  }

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
    'x-session-id': (await auth.getSessionId())!,
  };

  void _expectSuccess(http.Response response) {
    if (response.statusCode >= 300) {
      throw StateError('${response.statusCode}: ${response.body}');
    }
  }
}
