import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:protobuf/protobuf.dart';
import 'package:shopping/generated/shopping_sync.pb.dart';
import 'package:shopping/services/auth_service.dart';
import 'package:shopping/services/local_command_repository.dart';
import 'package:shopping/services/sync_service.dart';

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

void main() {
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
}
