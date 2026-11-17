import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:protobuf/protobuf.dart';
import 'package:seldon/generated/seldon_sync.pb.dart';
import 'package:seldon/constants/app_version.dart';
import 'package:seldon/services/app_update.dart';
import 'package:seldon/services/auth_service.dart';
import 'package:seldon/models/removed_item.dart';
import 'package:seldon/services/database.dart';
import 'package:seldon/services/local_command_repository.dart';
import 'package:seldon/services/removed_items.dart';
import 'package:seldon/services/sync_service.dart';

import '../support/fakes.dart';

const device = 'test-device';

class AlwaysOutdatedServer {
  AlwaysOutdatedServer(this.basketId);

  final String basketId;
  final List<String> addCommandIds = [];

  Future<http.Response> handle(http.Request request) async {
    if (request.url.path == '/sync') {
      final push = PushCommandsRequest.fromBuffer(request.bodyBytes);
      return _protobuf(
        PushCommandsResponse(
          results: [for (final command in push.commands) _result(command)],
        ),
      );
    }
    if (request.url.path == '/sync/state') {
      return _protobuf(
        SyncStateResponse(
          baskets: [_basketChange().basket.snapshot],
          cursor: Int64(1),
        ),
      );
    }
    final pull = PullChangesRequest.fromBuffer(request.bodyBytes);
    return _protobuf(
      PullChangesResponse(
        changes: [if (pull.afterCursor == 0) _basketChange()],
        nextCursor: Int64(1),
      ),
    );
  }

  CommandResult _result(CommandEnvelope command) {
    if (!command.hasAddBasketItem()) {
      return CommandResult(
        commandId: command.commandId,
        status: CommandStatus.COMMAND_STATUS_ACCEPTED,
      );
    }
    addCommandIds.add(command.commandId);
    return CommandResult(
      commandId: command.commandId,
      status: CommandStatus.COMMAND_STATUS_REJECTED,
      rejectionCode: 'version_conflict',
    );
  }

  ChangeEnvelope _basketChange() => ChangeEnvelope(
    cursor: Int64(1),
    basket: BasketChange(
      operation: ChangeOperation.CHANGE_OPERATION_UPSERT,
      basketId: basketId,
      version: Int64(1),
      snapshot: BasketSnapshot(
        id: basketId,
        name: 'Weekly',
        version: Int64(1),
        memberCount: 1,
      ),
    ),
  );

  http.Response _protobuf(GeneratedMessage message) =>
      http.Response.bytes(message.writeToBuffer(), 200);
}

class ConflictOnceServer {
  ConflictOnceServer(this.basketId);

  final String basketId;
  bool pullsFail = false;
  final List<String> addCommandIds = [];

  Future<http.Response> handle(http.Request request) async {
    if (request.url.path == '/sync') {
      final push = PushCommandsRequest.fromBuffer(request.bodyBytes);
      return _protobuf(
        PushCommandsResponse(
          results: [for (final command in push.commands) _result(command)],
        ),
      );
    }
    if (pullsFail) return http.Response('', 503);
    if (request.url.path == '/sync/state') {
      return _protobuf(
        SyncStateResponse(
          baskets: [
            BasketSnapshot(
              id: basketId,
              name: 'Weekly',
              version: Int64(1),
              memberCount: 1,
            ),
          ],
          cursor: Int64(1),
        ),
      );
    }
    final pull = PullChangesRequest.fromBuffer(request.bodyBytes);
    return _protobuf(
      PullChangesResponse(
        changes: [
          if (pull.afterCursor == 0)
            ChangeEnvelope(
              cursor: Int64(1),
              basket: BasketChange(
                operation: ChangeOperation.CHANGE_OPERATION_UPSERT,
                basketId: basketId,
                version: Int64(1),
                snapshot: BasketSnapshot(
                  id: basketId,
                  name: 'Weekly',
                  version: Int64(1),
                  memberCount: 1,
                ),
              ),
            ),
        ],
        nextCursor: Int64(1),
      ),
    );
  }

  CommandResult _result(CommandEnvelope command) {
    final conflicts = command.hasAddBasketItem() && addCommandIds.isEmpty;
    if (command.hasAddBasketItem()) addCommandIds.add(command.commandId);
    return CommandResult(
      commandId: command.commandId,
      status: conflicts
          ? CommandStatus.COMMAND_STATUS_REJECTED
          : CommandStatus.COMMAND_STATUS_ACCEPTED,
      rejectionCode: conflicts ? 'version_conflict' : '',
    );
  }
}

/// Its tables have both baskets further along than the device; the first move conflicts.
class MoveConflictServer {
  MoveConflictServer(this.state);

  final SyncStateResponse state;
  final List<MoveBasketItem> moves = [];
  final List<String> moveCommandIds = [];

  Future<http.Response> handle(http.Request request) async {
    if (request.url.path == '/sync') {
      final push = PushCommandsRequest.fromBuffer(request.bodyBytes);
      return _protobuf(
        PushCommandsResponse(
          results: [for (final command in push.commands) _result(command)],
        ),
      );
    }
    if (request.url.path == '/sync/state') return _protobuf(state);
    final pull = PullChangesRequest.fromBuffer(request.bodyBytes);
    return _protobuf(PullChangesResponse(nextCursor: pull.afterCursor));
  }

  CommandResult _result(CommandEnvelope command) {
    final conflicts = command.hasMoveBasketItem() && moves.isEmpty;
    if (command.hasMoveBasketItem()) {
      moves.add(command.moveBasketItem);
      moveCommandIds.add(command.commandId);
    }
    return CommandResult(
      commandId: command.commandId,
      status: conflicts
          ? CommandStatus.COMMAND_STATUS_REJECTED
          : CommandStatus.COMMAND_STATUS_ACCEPTED,
      rejectionCode: conflicts ? 'version_conflict' : '',
    );
  }
}

/// Its log still shows a basket that its tables say is gone.
class DriftedLogServer {
  DriftedLogServer(this.basketId);

  final String basketId;
  int stateRequests = 0;

  Future<http.Response> handle(http.Request request) async {
    if (request.url.path == '/sync/state') {
      stateRequests++;
      return _protobuf(SyncStateResponse(cursor: Int64(2)));
    }
    final pull = PullChangesRequest.fromBuffer(request.bodyBytes);
    final fresh = pull.afterCursor == 0;
    return _protobuf(
      PullChangesResponse(
        changes: [
          if (fresh)
            ChangeEnvelope(
              cursor: Int64(1),
              basket: BasketChange(
                operation: ChangeOperation.CHANGE_OPERATION_UPSERT,
                basketId: basketId,
                version: Int64(1),
                snapshot: BasketSnapshot(
                  id: basketId,
                  name: 'Weekly',
                  version: Int64(1),
                  memberCount: 1,
                ),
              ),
            ),
        ],
        nextCursor: fresh ? Int64(1) : pull.afterCursor,
        liveEntities: LiveEntities(),
      ),
    );
  }
}

/// Hands out [changes] one per pull, and accepts every pushed command.
class ScriptedLogServer {
  ScriptedLogServer(this.changes);

  final List<ChangeEnvelope> changes;

  Future<http.Response> handle(http.Request request) async {
    if (request.url.path == '/sync') {
      final push = PushCommandsRequest.fromBuffer(request.bodyBytes);
      return _protobuf(
        PushCommandsResponse(
          results: [
            for (final command in push.commands)
              CommandResult(
                commandId: command.commandId,
                status: CommandStatus.COMMAND_STATUS_ACCEPTED,
              ),
          ],
        ),
      );
    }
    final pull = PullChangesRequest.fromBuffer(request.bodyBytes);
    final next = changes
        .where((change) => change.cursor > pull.afterCursor)
        .take(1)
        .toList();
    return _protobuf(
      PullChangesResponse(
        changes: next,
        nextCursor: next.isEmpty ? pull.afterCursor : next.single.cursor,
      ),
    );
  }
}

ChangeEnvelope basketVersion(
  int cursor,
  String basketId,
  List<String> itemNames, {
  DateTime? at,
  List<String> movedOut = const [],
}) => ChangeEnvelope(
  cursor: Int64(cursor),
  commandId: 'someone-else-$cursor',
  createdAtMs: Int64((at ?? DateTime.now()).millisecondsSinceEpoch),
  basket: BasketChange(
    operation: ChangeOperation.CHANGE_OPERATION_UPSERT,
    basketId: basketId,
    version: Int64(cursor),
    movedOutItemIds: [for (final name in movedOut) 'item-$name'],
    snapshot: BasketSnapshot(
      id: basketId,
      name: 'Weekly',
      version: Int64(cursor),
      memberCount: 2,
      items: [
        for (final name in itemNames)
          BasketItemSnapshot(id: 'item-$name', name: name),
      ],
    ),
  ),
);

http.Response _protobuf(GeneratedMessage message) =>
    http.Response.bytes(message.writeToBuffer(), 200);

SyncService _syncService(
  DatabaseService database,
  Future<http.Response> Function(http.Request) handler,
) {
  final storage = InMemoryKeyValueStore();
  storage.write('session_token', 'session');
  return SyncService.withDependencies(
    database: database,
    auth: AuthService(
      baseUrl: 'http://server',
      storage: storage,
      database: database,
    ),
    connectivity: FakeOnlineStatus(),
    baseUrl: 'http://server',
    client: MockClient(handler),
  );
}

Future<void> _syncUntilIdle(SyncService sync) async {
  await sync.sync(force: true);
  while ((await sync.getSyncStatus()).isSyncing) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  test('every sync request names the app version, and the server\'s update '
      'hint is kept', () async {
    addTearDown(() => AppUpdateService().value = AppUpdate.none);
    final database = newInMemoryDatabase();
    final clients = <String?>[];
    final sync = _syncService(database, (request) async {
      clients.add(request.headers['X-Seldon-Client']);
      return http.Response('', 426, headers: {'x-seldon-update': 'required'});
    });

    await sync.sync(force: true);

    expect(clients, isNotEmpty);
    expect(clients.toSet(), {'android/$appVersion'});
    expect(AppUpdateService().value, AppUpdate.required);
    sync.dispose();
  });

  test('commands another engine left in flight are sent again', () async {
    final database = newInMemoryDatabase();
    final commands = LocalCommandRepository(database: database);
    await commands.createBasket('Weekly', deviceId: device);
    final db = await database.database;
    await db.update('outbox_commands', {'state': 'in_flight'});
    final pushed = <String>[];
    final sync = _syncService(database, (request) async {
      if (request.url.path == '/sync') {
        final push = PushCommandsRequest.fromBuffer(request.bodyBytes);
        pushed.addAll(push.commands.map((command) => command.commandId));
        return _protobuf(
          PushCommandsResponse(
            results: [
              for (final command in push.commands)
                CommandResult(
                  commandId: command.commandId,
                  status: CommandStatus.COMMAND_STATUS_ACCEPTED,
                ),
            ],
          ),
        );
      }
      return _protobuf(PullChangesResponse());
    });

    await sync.sync(force: true);

    expect(pushed, hasLength(1));
    sync.dispose();
  });

  test('starting does not wait for a server that never answers', () async {
    final database = newInMemoryDatabase();
    final hanging = Completer<http.Response>();
    final sync = _syncService(database, (_) => hanging.future);

    await sync.initialize().timeout(const Duration(seconds: 1));

    expect((await sync.getSyncStatus()).isSyncing, isTrue);
    sync.dispose();
  });

  test('a command that keeps conflicting is rebased a bounded number of times, '
      'each time under a new id', () async {
    final database = newInMemoryDatabase();
    final storage = InMemoryKeyValueStore();
    await storage.write('session_token', 'session');
    final commands = LocalCommandRepository(database: database);
    final basket = await commands.createBasket('Weekly', deviceId: device);
    await commands.addBasketItem(
      basketId: basket,
      name: 'Milk',
      deviceId: device,
    );
    final server = AlwaysOutdatedServer(basket);
    final sync = SyncService.withDependencies(
      database: database,
      auth: AuthService(
        baseUrl: 'http://server',
        storage: storage,
        database: database,
      ),
      connectivity: FakeOnlineStatus(),
      baseUrl: 'http://server',
      client: MockClient(server.handle),
    );
    Future<void> syncUntilIdle() async {
      await sync.sync(force: true);
      while ((await sync.getSyncStatus()).isSyncing) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }

    await syncUntilIdle();
    final attempts = server.addCommandIds.length;
    await syncUntilIdle();

    expect(attempts, greaterThan(1), reason: 'conflicts are rebased');
    expect(attempts, lessThan(10), reason: 'but not forever');
    expect(server.addCommandIds.length, attempts);
    expect(server.addCommandIds.toSet(), hasLength(attempts));
    final db = await database.database;
    final states = await db.query('outbox_commands', columns: ['state']);
    expect(states.map((row) => row['state']), ['acknowledged', 'rejected']);
    sync.dispose();
  });

  test('a rejection whose rebuild cannot be pulled keeps the local lists, '
      'and a later sync still rebases the command', () async {
    final database = newInMemoryDatabase();
    final commands = LocalCommandRepository(database: database);
    final basket = await commands.createBasket('Weekly', deviceId: device);
    await commands.addBasketItem(
      basketId: basket,
      name: 'Milk',
      deviceId: device,
    );
    final server = ConflictOnceServer(basket)..pullsFail = true;
    final sync = _syncService(database, server.handle);
    final db = await database.database;
    Future<List<Object?>> items() async => (await db.query(
      'basket_items',
      columns: ['name'],
    )).map((row) => row['name']).toList();

    await _syncUntilIdle(sync);

    expect(await items(), ['Milk']);
    expect(await db.query('baskets'), hasLength(1));

    server.pullsFail = false;
    await _syncUntilIdle(sync);

    expect(server.addCommandIds, hasLength(2));
    expect(server.addCommandIds.toSet(), hasLength(2));
    expect(await items(), ['Milk']);
    final states = await db.query('outbox_commands', columns: ['state']);
    expect(states.map((row) => row['state']), everyElement('acknowledged'));
    sync.dispose();
  });

  test('a conflicting move is rebased onto both baskets\' versions on the '
      'server', () async {
    final database = newInMemoryDatabase();
    final commands = LocalCommandRepository(database: database);
    final weekly = await commands.createBasket('Weekly', deviceId: device);
    final party = await commands.createBasket('Party', deviceId: device);
    final milk = await commands.addBasketItem(
      basketId: weekly,
      name: 'Milk',
      amount: '1l',
      deviceId: device,
    );
    await commands.moveBasketItems(
      sourceBasketId: weekly,
      basketItemIds: [milk],
      targetBasketId: party,
      deviceId: device,
    );
    final server = MoveConflictServer(
      SyncStateResponse(
        baskets: [
          BasketSnapshot(
            id: weekly,
            name: 'Weekly',
            version: Int64(5),
            memberCount: 2,
            items: [BasketItemSnapshot(id: milk, name: 'Milk', amount: '1l')],
          ),
          BasketSnapshot(
            id: party,
            name: 'Party',
            version: Int64(7),
            memberCount: 2,
          ),
        ],
        cursor: Int64(9),
      ),
    );
    final sync = _syncService(database, server.handle);
    final db = await database.database;

    await _syncUntilIdle(sync);

    expect(server.moves, hasLength(2));
    expect(server.moveCommandIds.toSet(), hasLength(2));
    final rebased = server.moves.last;
    expect(rebased.expectedSourceVersion, Int64(5));
    expect(rebased.expectedTargetVersion, Int64(7));
    expect(rebased.targetBasketItemId, server.moves.first.targetBasketItemId);
    final items = await db.query('basket_items');
    expect(items.map((row) => (row['basket_id'], row['name'], row['amount'])), [
      (party, 'Milk', '1l'),
    ]);
    sync.dispose();
  });

  test('a replica that differs from the server\'s tables is reloaded from '
      'them, once', () async {
    final database = newInMemoryDatabase();
    final server = DriftedLogServer('drifted-basket');
    final sync = _syncService(database, server.handle);
    final db = await database.database;

    await _syncUntilIdle(sync);
    await _syncUntilIdle(sync);

    expect(await db.query('baskets'), isEmpty);
    expect(server.stateRequests, 1);
    sync.dispose();
  });

  test(
    'old settled outbox entries are pruned, open and recent ones kept',
    () async {
      final database = newInMemoryDatabase();
      final db = await database.database;
      final old = DateTime.now()
          .subtract(const Duration(days: 8))
          .millisecondsSinceEpoch;
      final recent = DateTime.now().millisecondsSinceEpoch;
      Future<void> outbox(
        String id,
        String state,
        int createdAt, {
        String? code,
        int retries = 0,
      }) => db.insert('outbox_commands', {
        'command_id': id,
        'command': CommandEnvelope(commandId: id).writeToBuffer(),
        'state': state,
        'rejection_code': code,
        'retry_count': retries,
        'created_at': createdAt,
      });
      await outbox('old-acknowledged', 'acknowledged', old);
      await outbox('old-final', 'rejected', old, code: 'invalid_name');
      await outbox(
        'old-exhausted',
        'rejected',
        old,
        code: 'version_conflict',
        retries: 5,
      );
      await outbox('recent-acknowledged', 'acknowledged', recent);
      final sync = _syncService(
        database,
        (request) async => _protobuf(PullChangesResponse(nextCursor: Int64(0))),
      );

      await _syncUntilIdle(sync);

      final left = await db.query('outbox_commands', columns: ['command_id']);
      expect(left.map((row) => row['command_id']), ['recent-acknowledged']);
      sync.dispose();
    },
  );

  group('removals by other members', () {
    Future<List<String>> removedOnOtherDevices(
      DatabaseService database,
      String basketId,
    ) async => [
      for (final item in await recentlyRemoved(
        await database.database,
        basketId,
      ))
        if (item.reason == RemovalReason.elsewhere) item.name,
    ];

    Future<void> syncAll(SyncService sync, int pulls) async {
      for (var i = 0; i < pulls; i++) {
        await sync.sync(force: true);
      }
    }

    test('are remembered with the time the server saw them', () async {
      final database = newInMemoryDatabase();
      final removedAt = DateTime.now().subtract(const Duration(minutes: 5));
      final server = ScriptedLogServer([
        basketVersion(1, 'weekly', ['Milk', 'Bread']),
        basketVersion(2, 'weekly', ['Milk'], at: removedAt),
      ]);
      final sync = _syncService(database, server.handle);

      await syncAll(sync, 2);

      final removed = await recentlyRemoved(await database.database, 'weekly');
      expect(removed.single.name, 'Bread');
      expect(removed.single.reason, RemovalReason.elsewhere);
      expect(
        removed.single.removedAt.millisecondsSinceEpoch,
        removedAt.millisecondsSinceEpoch,
      );
      sync.dispose();
    });

    test('are not remembered when older than half an hour, or from a server '
        'that sends no time', () async {
      final database = newInMemoryDatabase();
      final server = ScriptedLogServer([
        basketVersion(1, 'weekly', ['Milk', 'Bread', 'Eggs']),
        basketVersion(2, 'weekly', [
          'Milk',
          'Eggs',
        ], at: DateTime.now().subtract(removedItemsWindow)),
        basketVersion(3, 'weekly', ['Milk'])..clearCreatedAtMs(),
      ]);
      final sync = _syncService(database, server.handle);

      await syncAll(sync, 3);

      expect(await removedOnOtherDevices(database, 'weekly'), isEmpty);
      sync.dispose();
    });

    test('include what we added earlier and someone else removed', () async {
      final database = newInMemoryDatabase();
      final server = ScriptedLogServer([
        basketVersion(1, 'weekly', ['Milk']),
      ]);
      final sync = _syncService(database, server.handle);
      await syncAll(sync, 1);
      final commands = LocalCommandRepository(database: database);
      await commands.addBasketItem(
        basketId: 'weekly',
        name: 'Eggs',
        deviceId: device,
      );
      final db = await database.database;
      final addedAt = DateTime.now().subtract(const Duration(minutes: 10));
      await db.update('outbox_commands', {
        'state': 'acknowledged',
        'created_at': addedAt.millisecondsSinceEpoch,
      });
      final eggs = (await db.query(
        'basket_items',
        where: "name = 'Eggs'",
      )).single;
      server.changes.addAll([
        ChangeEnvelope(
          cursor: Int64(2),
          commandId: 'someone-else-2',
          createdAtMs: Int64(
            addedAt.add(const Duration(minutes: 1)).millisecondsSinceEpoch,
          ),
          basket: BasketChange(
            operation: ChangeOperation.CHANGE_OPERATION_UPSERT,
            basketId: 'weekly',
            version: Int64(2),
            snapshot: BasketSnapshot(
              id: 'weekly',
              name: 'Weekly',
              version: Int64(2),
              memberCount: 2,
              items: [
                BasketItemSnapshot(id: 'item-Milk', name: 'Milk'),
                BasketItemSnapshot(id: eggs['id'] as String, name: 'Eggs'),
              ],
            ),
          ),
        ),
        basketVersion(3, 'weekly', ['Milk']),
      ]);

      await syncAll(sync, 3);

      expect(await removedOnOtherDevices(database, 'weekly'), ['Eggs']);
      sync.dispose();
    });

    test('do not include what was moved to another basket', () async {
      final database = newInMemoryDatabase();
      final server = ScriptedLogServer([
        basketVersion(1, 'weekly', ['Milk', 'Bread']),
        basketVersion(2, 'weekly', ['Milk'], movedOut: ['Bread']),
      ]);
      final sync = _syncService(database, server.handle);

      await syncAll(sync, 2);

      expect(await removedOnOtherDevices(database, 'weekly'), isEmpty);
      sync.dispose();
    });

    test('are not taken from an older version pulled again', () async {
      final database = newInMemoryDatabase();
      final server = ScriptedLogServer([
        basketVersion(1, 'weekly', ['Milk']),
        basketVersion(2, 'weekly', ['Milk', 'Eggs']),
      ]);
      final sync = _syncService(database, server.handle);
      await syncAll(sync, 2);
      final db = await database.database;
      await db.update('sync_state', {
        'value': 0,
      }, where: "key = 'server_cursor'");

      await syncAll(sync, 2);

      expect(await removedOnOtherDevices(database, 'weekly'), isEmpty);
      sync.dispose();
    });

    test('never include our own removals or additions', () async {
      final database = newInMemoryDatabase();
      final server = ScriptedLogServer([
        basketVersion(1, 'weekly', ['Milk', 'Bread']),
      ]);
      final sync = _syncService(database, server.handle);
      await syncAll(sync, 1);

      final commands = LocalCommandRepository(database: database);
      await commands.addBasketItem(
        basketId: 'weekly',
        name: 'Eggs',
        deviceId: device,
      );
      await commands.removeBasketItem(
        basketId: 'weekly',
        basketItemId: 'item-Bread',
        deviceId: device,
      );
      final db = await database.database;
      final ownRemoval =
          (await db.query(
                'outbox_commands',
                orderBy: 'sequence DESC',
                limit: 1,
              )).single['command_id']
              as String;
      server.changes.addAll([
        basketVersion(2, 'weekly', ['Milk', 'Bread']),
        ChangeEnvelope(
          cursor: Int64(3),
          commandId: ownRemoval,
          createdAtMs: Int64(DateTime.now().millisecondsSinceEpoch),
          basket: basketVersion(3, 'weekly', ['Milk']).basket,
        ),
      ]);

      await syncAll(sync, 3);

      expect(await removedOnOtherDevices(database, 'weekly'), isEmpty);
      final removed = await recentlyRemoved(db, 'weekly');
      expect(removed.map((item) => (item.name, item.reason)), [
        ('Bread', RemovalReason.deleted),
      ]);
      sync.dispose();
    });
  });
}
