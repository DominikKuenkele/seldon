import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:seldon/services/database.dart';
import 'package:seldon/services/diagnostics_log.dart';
import 'package:seldon/services/diagnostics_store.dart';
import 'package:seldon/services/local_command_repository.dart';

import '../support/fakes.dart';

const device = 'test-device';

void main() {
  late InMemoryDiagnosticsStore store;
  late DiagnosticsLog log;

  setUp(() {
    store = InMemoryDiagnosticsStore();
    log = DiagnosticsLog.withStore(store);
  });

  Future<void> queueBaskets(DatabaseService database, int count) async {
    final commands = LocalCommandRepository(
      database: database,
      diagnostics: log,
    );
    for (var index = 0; index < count; index++) {
      await commands.createBasket('Basket $index', deviceId: device);
    }
  }

  test('keeps only the latest events', () {
    for (var index = 0; index < DiagnosticsLog.maxEvents + 5; index++) {
      log.record('event', '$index');
    }

    expect(log.events, hasLength(DiagnosticsLog.maxEvents));
    expect(log.events.first.detail, '5');
    expect(log.events.last.detail, '${DiagnosticsLog.maxEvents + 4}');
  });

  test('events survive a restart through the store', () async {
    log.record('queued', '#1 createBasket');
    await pumpEventQueue();

    final restarted = DiagnosticsLog.withStore(store);

    expect(restarted.events.single.kind, 'queued');
    expect(restarted.events.single.detail, '#1 createBasket');
  });

  test('queued commands are logged and their sequence remembered', () async {
    final database = newInMemoryDatabase();
    await queueBaskets(database, 2);

    expect(log.recordedOutboxSequence, 2);
    expect(log.events.map((event) => event.kind), everyElement('queued'));
    expect(log.events.last.detail, startsWith('#2 createBasket '));
  });

  test('a database that kept every write passes the check', () async {
    final database = newInMemoryDatabase();
    await queueBaskets(database, 2);
    final db = await database.database;
    await db.delete('outbox_commands');

    await DiagnosticsLog.withStore(store).checkOutbox(db);

    expect(log.lastOutboxLoss, isNull);
    expect(log.recordedOutboxSequence, 2);
  });

  test('a database that lost writes is caught at the next start', () async {
    await queueBaskets(newInMemoryDatabase(), 3);
    final reloaded = newInMemoryDatabase();
    await queueBaskets(reloaded, 1);
    final restarted = DiagnosticsLog.withStore(store);

    await restarted.checkOutbox(await reloaded.database);

    final loss = restarted.lastOutboxLoss!;
    expect(loss.expected, 3);
    expect(loss.found, 1);
    expect(restarted.events.last.kind, 'outbox_loss');
    expect(
      restarted.recordedOutboxSequence,
      1,
      reason: 'the next start compares against what the database has now',
    );
  });

  test('a database recreated from scratch counts as lost writes', () async {
    await queueBaskets(newInMemoryDatabase(), 2);

    await log.checkOutbox(await newInMemoryDatabase().database);

    expect(log.lastOutboxLoss!.found, 0);
  });

  test('a downgrade recreating the database is not a loss', () async {
    final database = newInMemoryDatabase();
    await queueBaskets(database, 3);
    await log.checkOutbox(await database.database);
    final downgraded = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        singleInstance: false,
        onCreate: (db, _) => db.execute(
          'CREATE TABLE outbox_commands (sequence INTEGER PRIMARY KEY AUTOINCREMENT)',
        ),
      ),
    );

    await log.checkOutbox(downgraded);

    expect(log.lastOutboxLoss, isNull);
    expect(log.events.last.kind, 'downgraded');
    expect(log.recordedOutboxSequence, 0);
  });

  test('a first start has nothing to compare against', () async {
    await log.checkOutbox(await newInMemoryDatabase().database);

    expect(log.lastOutboxLoss, isNull);
    expect(log.events.single.kind, 'start');
  });
}
