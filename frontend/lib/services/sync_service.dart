import 'dart:async';
import 'dart:convert';

// ignore: depend_on_referenced_packages
import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../generated/seldon_sync.pb.dart';
import '../models/removed_item.dart';
import 'app_update.dart';
import 'auth_service.dart';
import 'connectivity_service.dart';
import 'database.dart';
import 'diagnostics_log.dart';
import 'home_widgets.dart';
import 'local_command_repository.dart';
import 'removed_items.dart';
import 'server_config.dart';

const _uuid = Uuid();

class SyncRejection {
  SyncRejection({
    required this.commandId,
    required this.code,
    required this.message,
  });

  final String commandId;
  final String code;
  final String message;
}

const _clockSkewMargin = Duration(minutes: 2);

class SyncService {
  static final SyncService _instance = SyncService.withDependencies(
    database: DatabaseService(),
    auth: AuthService(),
    connectivity: ConnectivityService(),
  );
  factory SyncService() => _instance;

  /// A separate sync engine, e.g. one per simulated device in tests.
  SyncService.withDependencies({
    required this._database,
    required AuthService auth,
    required this._connectivity,
    this._baseUrl,
    http.Client? client,
    DiagnosticsLog? diagnostics,
  }) : _authService = auth,
       _client = client ?? http.Client(),
       _diagnostics = diagnostics ?? DiagnosticsLog();

  static const int _pushBatchSize = 200;
  static const int _pullBatchSize = 500;
  static const Duration _requestTimeout = Duration(seconds: 30);
  static const Duration _baseBackoff = Duration(seconds: 5);
  static const Duration _maxBackoff = Duration(minutes: 5);

  static const Duration _fallbackPollInterval = Duration(minutes: 5);
  static const int _maxRebaseRetries = 5;
  static const Duration _outboxRetention = Duration(days: 7);

  final String? _baseUrl;
  String get baseUrl => _baseUrl ?? ServerConfig.apiUrl;
  final DatabaseService _database;
  final OnlineStatus _connectivity;
  final AuthService _authService;
  final http.Client _client;
  final DiagnosticsLog _diagnostics;

  bool _isSyncing = false;
  bool _syncAgainRequested = false;
  int _consecutiveFailures = 0;
  DateTime? _nextRetryAt;
  DateTime? _lastSuccessfulSyncAt;

  bool liveUpdatesConnected = false;
  StreamSubscription<bool>? _connectivitySubscription;
  Timer? _periodicSyncTimer;
  final StreamController<SyncStatus> _syncStatusController =
      StreamController<SyncStatus>.broadcast();
  final StreamController<void> _dataRefreshController =
      StreamController<void>.broadcast();
  final StreamController<SyncRejection> _rejectionController =
      StreamController<SyncRejection>.broadcast();
  final StreamController<void> _authenticationFailureController =
      StreamController<void>.broadcast();

  Stream<SyncStatus> get syncStatusStream => _syncStatusController.stream;

  Stream<void> get dataRefreshStream => _dataRefreshController.stream;

  Stream<SyncRejection> get rejectionStream => _rejectionController.stream;

  Stream<void> get authenticationFailureStream =>
      _authenticationFailureController.stream;

  Future<void> initialize() async {
    final db = await _database.database;
    await _revertInFlight(db);
    await _pruneOutbox(db);
    await _connectivity.initialize();

    _connectivitySubscription = _connectivity.onlineStatusStream.listen((
      isOnline,
    ) {
      // A strong signal: retry now, ignoring backoff from earlier failures.
      if (isOnline) sync(force: true);
    });

    _periodicSyncTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_connectivity.isOnline && !_liveUpdatesCoverPolling) sync();
    });

    if (_connectivity.isOnline) unawaited(sync());
  }

  Future<bool> sync({bool force = false}) async {
    if (_isSyncing) {
      // That sync's pull may not include this change, so run once more afterwards.
      _syncAgainRequested = true;
      return false;
    }
    // Set before any await, so two near-simultaneous callers can't both start a sync.
    _isSyncing = true;
    try {
      if (!_connectivity.isOnline) {
        _diagnostics.record('sync_skipped', 'offline');
        return false;
      }
      final nextRetryAt = _nextRetryAt;
      if (!force &&
          nextRetryAt != null &&
          DateTime.now().isBefore(nextRetryAt)) {
        return false;
      }

      final sessionToken = await _authService.ensureSession();
      if (sessionToken == null) return false;

      unawaited(_notifySyncStatus());
      final pushed = await _push(sessionToken);
      final succeeded = pushed && await _pull(sessionToken);
      _recordAttemptResult(succeeded);
      if (succeeded) {
        final db = await _database.database;
        if (await _hasUnrebasedConflicts(db)) await _reconcile(sessionToken);
        await _pruneOutbox(db);
        unawaited(publishHomeWidgets(syncedAt: DateTime.now()));
      }
      return succeeded;
    } finally {
      _isSyncing = false;
      unawaited(_notifySyncStatus());
      if (_syncAgainRequested) {
        _syncAgainRequested = false;
        unawaited(sync());
      }
    }
  }

  bool get _liveUpdatesCoverPolling {
    final lastSuccess = _lastSuccessfulSyncAt;
    return liveUpdatesConnected &&
        lastSuccess != null &&
        DateTime.now().difference(lastSuccess) < _fallbackPollInterval;
  }

  void _recordAttemptResult(bool succeeded) {
    if (succeeded) {
      _lastSuccessfulSyncAt = DateTime.now();
      _consecutiveFailures = 0;
      _nextRetryAt = null;
      return;
    }
    _consecutiveFailures++;
    final backoff =
        _baseBackoff * (1 << (_consecutiveFailures - 1).clamp(0, 10));
    _nextRetryAt = DateTime.now().add(
      backoff > _maxBackoff ? _maxBackoff : backoff,
    );
  }

  Future<bool> _push(String sessionToken) async {
    final rejections = <SyncRejection>[];
    try {
      // The widget's engines share this outbox and may die mid-push; resending is
      // safe, the server deduplicates by command id.
      await _revertInFlight(await _database.database);
      return await _pushLoop(sessionToken, rejections);
    } catch (error) {
      debugPrint('[SyncService] push failed: $error');
      await _revertInFlight(await _database.database);
      return false;
    } finally {
      if (rejections.isNotEmpty) {
        await _reconcileRejections(sessionToken, rejections);
      }
    }
  }

  Future<bool> _pushLoop(
    String sessionToken,
    List<SyncRejection> rejections,
  ) async {
    final db = await _database.database;
    while (true) {
      final rows = await db.query(
        'outbox_commands',
        where: "state = 'pending'",
        orderBy: 'sequence ASC',
        limit: _pushBatchSize,
      );
      if (rows.isEmpty) return true;

      final sequences = rows.map((row) => row['sequence'] as int).toList();
      final placeholders = List.filled(sequences.length, '?').join(',');
      await db.update(
        'outbox_commands',
        {'state': 'in_flight'},
        where: 'sequence IN ($placeholders)',
        whereArgs: sequences,
      );

      final commands = rows
          .map((row) => CommandEnvelope.fromBuffer(row['command'] as List<int>))
          .toList();
      final request = PushCommandsRequest(commands: commands);

      http.Response response;
      try {
        response = await _client
            .post(
              Uri.parse('$baseUrl/sync'),
              headers: {
                'Content-Type': 'application/x-protobuf',
                'Authorization': 'Bearer $sessionToken',
                ...clientHeaders(),
              },
              body: request.writeToBuffer(),
            )
            .timeout(_requestTimeout);
      } catch (error) {
        _diagnostics.record('push_failed', '${error.runtimeType}');
        await _revertInFlight(db);
        return false;
      }
      AppUpdateService().observe(response);

      if (response.statusCode != 200) {
        _diagnostics.record('push_failed', 'http ${response.statusCode}');
        await _revertInFlight(db);
        if (response.statusCode == 401) await _handleUnauthorized();
        return false;
      }

      final pushResponse = PushCommandsResponse.fromBuffer(response.bodyBytes);
      final accepted = pushResponse.results
          .where(
            (result) => result.status == CommandStatus.COMMAND_STATUS_ACCEPTED,
          )
          .length;
      _diagnostics.record(
        'pushed',
        '$accepted accepted, ${pushResponse.results.length - accepted} rejected',
      );
      await db.transaction((transaction) async {
        for (final result in pushResponse.results) {
          if (result.status == CommandStatus.COMMAND_STATUS_ACCEPTED) {
            await transaction.update(
              'outbox_commands',
              {'state': 'acknowledged'},
              where: 'command_id = ?',
              whereArgs: [result.commandId],
            );
          } else {
            await transaction.update(
              'outbox_commands',
              {
                'state': 'rejected',
                'rejection_code': result.rejectionCode,
                'rejection_message': result.rejectionMessage,
              },
              where: 'command_id = ?',
              whereArgs: [result.commandId],
            );
            rejections.add(
              SyncRejection(
                commandId: result.commandId,
                code: result.rejectionCode,
                message: result.rejectionMessage,
              ),
            );
          }
        }
      });

      if (rows.length < _pushBatchSize) return true;
    }
  }

  Future<void> _reconcileRejections(
    String sessionToken,
    List<SyncRejection> rejections,
  ) async {
    for (final rejection in rejections) {
      _emit(_rejectionController, rejection);
    }
    await _reconcile(sessionToken);
  }

  /// There's no per-entity refetch, so rebuild the replica from cursor 0. Commands
  /// queued behind a conflicting one only failed because of it, so they get rebased.
  /// Without the full log nothing changes, and a later sync tries again.
  Future<void> _reconcile(String sessionToken) async {
    if (!await _rebuildReplica(sessionToken)) return;
    if (await _rebaseVersionConflicts(await _database.database)) {
      _syncAgainRequested = true;
    }
  }

  Future<bool> _hasUnrebasedConflicts(Database db) async {
    final rows = await db.query(
      'outbox_commands',
      columns: ['sequence'],
      where:
          "state = 'rejected' AND rejection_code = 'version_conflict' "
          'AND retry_count < ?',
      whereArgs: [_maxRebaseRetries],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// Loads the server's tables rather than replaying its log, so a log that
  /// contradicts them can't keep the replica wrong.
  Future<bool> _rebuildReplica(String sessionToken) async {
    final state = await _requestState(sessionToken);
    if (state == null) {
      _diagnostics.record('rebuild_failed');
      return false;
    }
    _diagnostics.record(
      'rebuilt',
      '${state.baskets.length} baskets, ${state.shops.length} shops',
    );
    final db = await _database.database;
    await db.transaction((transaction) async {
      await transaction.delete('basket_items');
      await transaction.delete('baskets');
      await transaction.delete('shops');
      for (final basket in state.baskets) {
        await _upsertBasket(transaction, basket);
      }
      for (final shop in state.shops) {
        await _upsertShop(transaction, shop);
      }
      await _saveServerCursor(transaction, state.cursor.toInt());
    });
    _emit(_dataRefreshController, null);
    return true;
  }

  /// Only meaningful without unsent commands, whose optimistic changes the server
  /// hasn't seen yet.
  Future<bool> _replicaDrifted(
    Database db,
    LiveEntities server,
  ) => db.transaction((transaction) async {
    final unsent = await transaction.query(
      'outbox_commands',
      columns: ['sequence'],
      where: "state IN ('pending', 'in_flight')",
      limit: 1,
    );
    if (unsent.isNotEmpty) return false;
    final local = <String>{};
    for (final table in ['baskets', 'shops']) {
      final rows = await transaction.query(
        table,
        columns: ['id', 'version', 'member_count'],
        where: 'deleted_at IS NULL',
      );
      final type = table == 'baskets'
          ? EntityType.ENTITY_TYPE_BASKET
          : EntityType.ENTITY_TYPE_SHOP;
      for (final row in rows) {
        local.add(
          '${type.value}:${row['id']}:${row['version']}:${row['member_count']}',
        );
      }
    }
    final expected = {
      for (final entity in server.entities)
        '${entity.entityType.value}:${entity.id}:${entity.version}:'
            '${_memberCount(entity.memberCount)}',
    };
    return !setEquals(local, expected);
  });

  Future<void> _pruneOutbox(Database db) => db.delete(
    'outbox_commands',
    where:
        "created_at < ? AND (state = 'acknowledged' OR (state = 'rejected' "
        "AND (rejection_code IS NOT 'version_conflict' OR retry_count >= ?)))",
    whereArgs: [
      DateTime.now().subtract(_outboxRetention).millisecondsSinceEpoch,
      _maxRebaseRetries,
    ],
  );

  /// Only version_conflict is transient; retrying other rejections would just loop.
  Future<bool> _rebaseVersionConflicts(Database db) async {
    final rows = await db.query(
      'outbox_commands',
      where:
          "state = 'rejected' AND rejection_code = 'version_conflict' "
          'AND retry_count < ?',
      whereArgs: [_maxRebaseRetries],
      orderBy: 'sequence ASC',
    );
    if (rows.isEmpty) return false;

    var rebasedAny = false;
    await db.transaction((transaction) async {
      for (final row in rows) {
        final original = CommandEnvelope.fromBuffer(
          row['command'] as List<int>,
        );
        final outcome = await _rebuildForRetry(transaction, original);
        final rebuilt = outcome.rebuilt;
        if (rebuilt != null) {
          await transaction.update(
            'outbox_commands',
            {
              'command_id': rebuilt.commandId,
              'command': rebuilt.writeToBuffer(),
              'state': 'pending',
              'rejection_code': null,
              'rejection_message': null,
              'retry_count': (row['retry_count'] as int) + 1,
            },
            where: 'sequence = ?',
            whereArgs: [row['sequence']],
          );
          rebasedAny = true;
        } else if (outcome.satisfied) {
          await transaction.update(
            'outbox_commands',
            {'state': 'acknowledged'},
            where: 'sequence = ?',
            whereArgs: [row['sequence']],
          );
        } else {
          // Its entity is gone, so it's final; otherwise every sync would reconcile again.
          await transaction.update(
            'outbox_commands',
            {'retry_count': _maxRebaseRetries},
            where: 'sequence = ?',
            whereArgs: [row['sequence']],
          );
        }
      }
    });
    return rebasedAny;
  }

  Future<_RetryOutcome> _rebuildForRetry(
    Transaction transaction,
    CommandEnvelope original,
  ) {
    switch (original.whichCommand()) {
      case CommandEnvelope_Command.addBasketItem:
        return _rebuildAddBasketItem(transaction, original);
      case CommandEnvelope_Command.removeBasketItem:
        return _rebuildRemoveBasketItem(transaction, original);
      case CommandEnvelope_Command.setBasketItemAmount:
        return _rebuildSetBasketItemAmount(transaction, original);
      case CommandEnvelope_Command.consumeBasketItem:
        return _rebuildConsumeBasketItem(transaction, original);
      case CommandEnvelope_Command.moveBasketItem:
        return _rebuildMoveBasketItem(transaction, original);
      case CommandEnvelope_Command.deleteBasket:
        return _rebuildDeleteBasket(transaction, original);
      case CommandEnvelope_Command.deleteShop:
        return _rebuildDeleteShop(transaction, original);
      case CommandEnvelope_Command.renameBasket:
        return _rebuildRenameBasket(transaction, original);
      case CommandEnvelope_Command.renameShop:
        return _rebuildRenameShop(transaction, original);
      case CommandEnvelope_Command.setShopLocation:
        return _rebuildSetShopLocation(transaction, original);
      case CommandEnvelope_Command.createBasket:
      case CommandEnvelope_Command.createShop:
      case CommandEnvelope_Command.notSet:
        // Create* carry no expected_version, so they never conflict.
        return Future.value(const _RetryOutcome.abandoned());
    }
  }

  Future<_RetryOutcome> _rebuildAddBasketItem(
    Transaction transaction,
    CommandEnvelope original,
  ) async {
    final add = original.addBasketItem;
    final basketRows = await transaction.query(
      'baskets',
      columns: ['version'],
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [add.basketId],
    );
    if (basketRows.isEmpty) return const _RetryOutcome.abandoned();

    final existing = await transaction.query(
      'basket_items',
      where: 'id = ?',
      whereArgs: [add.basketItemId],
    );
    if (existing.isEmpty) {
      final nextOrder =
          Sqflite.firstIntValue(
            await transaction.rawQuery(
              'SELECT COALESCE(MAX(display_order), -1) + 1 FROM basket_items WHERE basket_id = ?',
              [add.basketId],
            ),
          ) ??
          0;
      await transaction.insert('basket_items', {
        'id': add.basketItemId,
        'basket_id': add.basketId,
        'canonical_item_id': await knownCanonicalItemId(
          transaction,
          add.itemName,
        ),
        'name': add.itemName,
        'amount': add.amount,
        'display_order': nextOrder,
      });
    }
    final expectedVersion = basketRows.first['version'] as int;
    await transaction.update(
      'baskets',
      {
        'version': expectedVersion + 1,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [add.basketId],
    );
    return _RetryOutcome.rebuilt(
      CommandEnvelope(
        commandId: _uuid.v4(),
        deviceId: original.deviceId,
        clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
        addBasketItem: AddBasketItem(
          basketId: add.basketId,
          basketItemId: add.basketItemId,
          itemName: add.itemName,
          amount: add.amount,
          expectedBasketVersion: Int64(expectedVersion),
        ),
      ),
    );
  }

  Future<_RetryOutcome> _rebuildRemoveBasketItem(
    Transaction transaction,
    CommandEnvelope original,
  ) async {
    final remove = original.removeBasketItem;
    final basketRows = await transaction.query(
      'baskets',
      columns: ['version'],
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [remove.basketId],
    );
    if (basketRows.isEmpty) return const _RetryOutcome.abandoned();

    final itemRows = await transaction.query(
      'basket_items',
      where: 'id = ? AND basket_id = ?',
      whereArgs: [remove.basketItemId, remove.basketId],
    );
    if (itemRows.isEmpty) return const _RetryOutcome.satisfied();

    await transaction.delete(
      'basket_items',
      where: 'id = ? AND basket_id = ?',
      whereArgs: [remove.basketItemId, remove.basketId],
    );
    final expectedVersion = basketRows.first['version'] as int;
    await transaction.update(
      'baskets',
      {
        'version': expectedVersion + 1,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [remove.basketId],
    );
    return _RetryOutcome.rebuilt(
      CommandEnvelope(
        commandId: _uuid.v4(),
        deviceId: original.deviceId,
        clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
        removeBasketItem: RemoveBasketItem(
          basketId: remove.basketId,
          basketItemId: remove.basketItemId,
          expectedBasketVersion: Int64(expectedVersion),
        ),
      ),
    );
  }

  Future<_RetryOutcome> _rebuildSetBasketItemAmount(
    Transaction transaction,
    CommandEnvelope original,
  ) async {
    final set = original.setBasketItemAmount;
    final basketRows = await transaction.query(
      'baskets',
      columns: ['version'],
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [set.basketId],
    );
    if (basketRows.isEmpty) return const _RetryOutcome.abandoned();

    final itemRows = await transaction.query(
      'basket_items',
      where: 'id = ? AND basket_id = ?',
      whereArgs: [set.basketItemId, set.basketId],
    );
    if (itemRows.isEmpty) return const _RetryOutcome.abandoned();

    await transaction.update(
      'basket_items',
      {'amount': set.amount},
      where: 'id = ?',
      whereArgs: [set.basketItemId],
    );
    final expectedVersion = basketRows.first['version'] as int;
    await transaction.update(
      'baskets',
      {
        'version': expectedVersion + 1,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [set.basketId],
    );
    return _RetryOutcome.rebuilt(
      CommandEnvelope(
        commandId: _uuid.v4(),
        deviceId: original.deviceId,
        clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
        setBasketItemAmount: SetBasketItemAmount(
          basketId: set.basketId,
          basketItemId: set.basketItemId,
          amount: set.amount,
          expectedBasketVersion: Int64(expectedVersion),
        ),
      ),
    );
  }

  Future<_RetryOutcome> _rebuildConsumeBasketItem(
    Transaction transaction,
    CommandEnvelope original,
  ) async {
    final consume = original.consumeBasketItem;
    final basketRows = await transaction.query(
      'baskets',
      columns: ['version'],
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [consume.basketId],
    );
    if (basketRows.isEmpty) return const _RetryOutcome.abandoned();

    final shopRows = await transaction.query(
      'shops',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [consume.shopId],
    );
    if (shopRows.isEmpty) return const _RetryOutcome.abandoned();

    final itemRows = await transaction.query(
      'basket_items',
      where: 'id = ? AND basket_id = ?',
      whereArgs: [consume.basketItemId, consume.basketId],
    );
    if (itemRows.isEmpty) return const _RetryOutcome.satisfied();

    await transaction.delete(
      'basket_items',
      where: 'id = ? AND basket_id = ?',
      whereArgs: [consume.basketItemId, consume.basketId],
    );
    final expectedVersion = basketRows.first['version'] as int;
    await transaction.update(
      'baskets',
      {
        'version': expectedVersion + 1,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [consume.basketId],
    );
    return _RetryOutcome.rebuilt(
      CommandEnvelope(
        commandId: _uuid.v4(),
        deviceId: original.deviceId,
        clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
        consumeBasketItem: ConsumeBasketItem(
          basketId: consume.basketId,
          basketItemId: consume.basketItemId,
          shopId: consume.shopId,
          expectedBasketVersion: Int64(expectedVersion),
        ),
      ),
    );
  }

  Future<_RetryOutcome> _rebuildMoveBasketItem(
    Transaction transaction,
    CommandEnvelope original,
  ) async {
    final move = original.moveBasketItem;
    final versions = <String, int>{};
    for (final basketId in [move.sourceBasketId, move.targetBasketId]) {
      final rows = await transaction.query(
        'baskets',
        columns: ['version'],
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [basketId],
      );
      if (rows.isEmpty) return const _RetryOutcome.abandoned();
      versions[basketId] = rows.single['version'] as int;
    }
    final moved = await moveBasketItemLocally(
      transaction,
      sourceBasketId: move.sourceBasketId,
      basketItemId: move.basketItemId,
      targetBasketId: move.targetBasketId,
      targetBasketItemId: move.targetBasketItemId,
    );
    if (!moved) return const _RetryOutcome.abandoned();
    for (final MapEntry(key: basketId, value: version) in versions.entries) {
      await transaction.update(
        'baskets',
        {
          'version': version + 1,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'id = ?',
        whereArgs: [basketId],
      );
    }
    return _RetryOutcome.rebuilt(
      CommandEnvelope(
        commandId: _uuid.v4(),
        deviceId: original.deviceId,
        clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
        moveBasketItem: MoveBasketItem(
          sourceBasketId: move.sourceBasketId,
          basketItemId: move.basketItemId,
          expectedSourceVersion: Int64(versions[move.sourceBasketId]!),
          targetBasketId: move.targetBasketId,
          targetBasketItemId: move.targetBasketItemId,
          expectedTargetVersion: Int64(versions[move.targetBasketId]!),
        ),
      ),
    );
  }

  Future<_RetryOutcome> _rebuildDeleteBasket(
    Transaction transaction,
    CommandEnvelope original,
  ) async {
    final delete = original.deleteBasket;
    final basketRows = await transaction.query(
      'baskets',
      columns: ['version'],
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [delete.basketId],
    );
    if (basketRows.isEmpty) return const _RetryOutcome.satisfied();

    await transaction.update(
      'baskets',
      {'deleted_at': DateTime.now().millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [delete.basketId],
    );
    final expectedVersion = basketRows.first['version'] as int;
    return _RetryOutcome.rebuilt(
      CommandEnvelope(
        commandId: _uuid.v4(),
        deviceId: original.deviceId,
        clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
        deleteBasket: DeleteBasket(
          basketId: delete.basketId,
          expectedVersion: Int64(expectedVersion),
        ),
      ),
    );
  }

  Future<_RetryOutcome> _rebuildDeleteShop(
    Transaction transaction,
    CommandEnvelope original,
  ) async {
    final delete = original.deleteShop;
    final shopRows = await transaction.query(
      'shops',
      columns: ['version'],
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [delete.shopId],
    );
    if (shopRows.isEmpty) return const _RetryOutcome.satisfied();

    await transaction.update(
      'shops',
      {'deleted_at': DateTime.now().millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [delete.shopId],
    );
    final expectedVersion = shopRows.first['version'] as int;
    return _RetryOutcome.rebuilt(
      CommandEnvelope(
        commandId: _uuid.v4(),
        deviceId: original.deviceId,
        clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
        deleteShop: DeleteShop(
          shopId: delete.shopId,
          expectedVersion: Int64(expectedVersion),
        ),
      ),
    );
  }

  Future<_RetryOutcome> _rebuildRenameBasket(
    Transaction transaction,
    CommandEnvelope original,
  ) async {
    final rename = original.renameBasket;
    final basketRows = await transaction.query(
      'baskets',
      columns: ['version'],
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [rename.basketId],
    );
    if (basketRows.isEmpty) return const _RetryOutcome.abandoned();

    final expectedVersion = basketRows.first['version'] as int;
    await transaction.update(
      'baskets',
      {
        'name': rename.name,
        'version': expectedVersion + 1,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [rename.basketId],
    );
    return _RetryOutcome.rebuilt(
      CommandEnvelope(
        commandId: _uuid.v4(),
        deviceId: original.deviceId,
        clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
        renameBasket: RenameBasket(
          basketId: rename.basketId,
          name: rename.name,
          expectedVersion: Int64(expectedVersion),
        ),
      ),
    );
  }

  Future<_RetryOutcome> _rebuildRenameShop(
    Transaction transaction,
    CommandEnvelope original,
  ) async {
    final rename = original.renameShop;
    final shopRows = await transaction.query(
      'shops',
      columns: ['version'],
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [rename.shopId],
    );
    if (shopRows.isEmpty) return const _RetryOutcome.abandoned();

    final expectedVersion = shopRows.first['version'] as int;
    await transaction.update(
      'shops',
      {
        'name': rename.name,
        'version': expectedVersion + 1,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [rename.shopId],
    );
    return _RetryOutcome.rebuilt(
      CommandEnvelope(
        commandId: _uuid.v4(),
        deviceId: original.deviceId,
        clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
        renameShop: RenameShop(
          shopId: rename.shopId,
          name: rename.name,
          expectedVersion: Int64(expectedVersion),
        ),
      ),
    );
  }

  Future<_RetryOutcome> _rebuildSetShopLocation(
    Transaction transaction,
    CommandEnvelope original,
  ) async {
    final set = original.setShopLocation;
    final shopRows = await transaction.query(
      'shops',
      columns: ['version'],
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [set.shopId],
    );
    if (shopRows.isEmpty) return const _RetryOutcome.abandoned();

    final expectedVersion = shopRows.first['version'] as int;
    await transaction.update(
      'shops',
      {
        'latitude': set.hasLocation() ? set.location.latitude : null,
        'longitude': set.hasLocation() ? set.location.longitude : null,
        'version': expectedVersion + 1,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [set.shopId],
    );
    return _RetryOutcome.rebuilt(
      CommandEnvelope(
        commandId: _uuid.v4(),
        deviceId: original.deviceId,
        clientTimestampMs: Int64(DateTime.now().millisecondsSinceEpoch),
        setShopLocation: SetShopLocation(
          shopId: set.shopId,
          location: set.hasLocation() ? set.location : null,
          expectedVersion: Int64(expectedVersion),
        ),
      ),
    );
  }

  Future<void> _revertInFlight(Database db) async {
    await db.update('outbox_commands', {
      'state': 'pending',
    }, where: "state = 'in_flight'");
  }

  Future<void> _handleUnauthorized() async {
    await _authService.invalidateSession();
    _emit(_authenticationFailureController, null);
  }

  Future<bool> _pull(String sessionToken) async {
    final db = await _database.database;
    while (true) {
      final cursor = await _serverCursor(db);
      final page = await _requestPage(sessionToken, cursor);
      if (page == null) {
        _diagnostics.record('pull_failed', 'after #$cursor');
        return false;
      }
      if (page.changes.isNotEmpty) {
        _diagnostics.record(
          'pulled',
          '${page.changes.length} changes after #$cursor',
        );
        await db.transaction((transaction) async {
          await _applyChanges(
            transaction,
            page.changes,
            page.nextCursor.toInt(),
          );
        });
        _emit(_dataRefreshController, null);
      }
      if (page.hasMore) continue;
      if (page.hasLiveEntities() &&
          await _replicaDrifted(db, page.liveEntities)) {
        _diagnostics.record('drift');
        return _rebuildReplica(sessionToken);
      }
      return true;
    }
  }

  Future<PullChangesResponse?> _requestPage(
    String sessionToken,
    int afterCursor,
  ) async {
    final request = PullChangesRequest(
      afterCursor: Int64(afterCursor),
      limit: _pullBatchSize,
    );
    final response = await _send(
      _client.post(
        Uri.parse('$baseUrl/sync/changes'),
        headers: _headers(sessionToken),
        body: request.writeToBuffer(),
      ),
    );
    if (response == null) return null;
    try {
      return PullChangesResponse.fromBuffer(response.bodyBytes);
    } on Exception {
      return null;
    }
  }

  Future<SyncStateResponse?> _requestState(String sessionToken) async {
    final response = await _send(
      _client.get(
        Uri.parse('$baseUrl/sync/state'),
        headers: _headers(sessionToken),
      ),
    );
    if (response == null) return null;
    try {
      return SyncStateResponse.fromBuffer(response.bodyBytes);
    } on Exception {
      return null;
    }
  }

  Map<String, String> _headers(String sessionToken) => {
    'Content-Type': 'application/x-protobuf',
    'Authorization': 'Bearer $sessionToken',
    ...clientHeaders(),
  };

  Future<http.Response?> _send(Future<http.Response> request) async {
    final http.Response response;
    try {
      response = await request.timeout(_requestTimeout);
    } catch (_) {
      return null;
    }
    AppUpdateService().observe(response);
    if (response.statusCode != 200) {
      if (response.statusCode == 401) await _handleUnauthorized();
      return null;
    }
    return response;
  }

  Future<void> _applyChanges(
    Transaction transaction,
    List<ChangeEnvelope> changes,
    int cursor,
  ) async {
    for (final change in changes) {
      await _applyChange(transaction, change);
    }
    await _saveServerCursor(transaction, cursor);
  }

  Future<void> _saveServerCursor(Transaction transaction, int cursor) =>
      transaction.insert('sync_state', {
        'key': 'server_cursor',
        'value': cursor,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<int> _serverCursor(Database db) async {
    final rows = await db.query('sync_state', where: "key = 'server_cursor'");
    if (rows.isEmpty) return 0;
    return rows.first['value'] as int? ?? 0;
  }

  Future<void> _applyChange(
    Transaction transaction,
    ChangeEnvelope change,
  ) async {
    switch (change.whichChange()) {
      case ChangeEnvelope_Change.basket:
        await _applyBasketChange(transaction, change);
      case ChangeEnvelope_Change.shop:
        await _applyShopChange(transaction, change.shop);
      case ChangeEnvelope_Change.notSet:
        break;
    }
  }

  Future<void> _applyBasketChange(
    Transaction transaction,
    ChangeEnvelope envelope,
  ) async {
    final change = envelope.basket;
    if (change.operation == ChangeOperation.CHANGE_OPERATION_DELETE) {
      await transaction.update(
        'baskets',
        {'deleted_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [change.basketId],
      );
      return;
    }
    await _recordRemovedElsewhere(transaction, envelope);
    await _upsertBasket(transaction, change.snapshot);
  }

  /// Our own removals were recorded when made, and our own additions are
  /// missing from snapshots older than them.
  Future<void> _recordRemovedElsewhere(
    Transaction transaction,
    ChangeEnvelope envelope,
  ) async {
    if (envelope.createdAtMs == 0) return;
    final changedAt = DateTime.fromMillisecondsSinceEpoch(
      envelope.createdAtMs.toInt(),
    );
    if (DateTime.now().difference(changedAt) >= removedItemsWindow) return;
    final ownCommand = await transaction.query(
      'outbox_commands',
      columns: ['sequence'],
      where: 'command_id = ?',
      whereArgs: [envelope.commandId],
      limit: 1,
    );
    if (ownCommand.isNotEmpty) return;

    final snapshot = envelope.basket.snapshot;
    // Older than our copy, as when the log is pulled again from the start.
    final ours = await transaction.query(
      'baskets',
      columns: ['version'],
      where: 'id = ?',
      whereArgs: [snapshot.id],
    );
    if (ours.isNotEmpty &&
        (ours.single['version'] as int) > snapshot.version.toInt()) {
      return;
    }
    final kept = {
      for (final item in snapshot.items) item.id,
      ...envelope.basket.movedOutItemIds,
    };
    final ownAdditions = await _ownAddedItemIds(transaction, changedAt);
    final local = await transaction.query(
      'basket_items',
      where: 'basket_id = ?',
      whereArgs: [snapshot.id],
    );
    for (final item in local) {
      final id = item['id'] as String;
      if (kept.contains(id) || ownAdditions.contains(id)) continue;
      await recordRemoval(
        transaction,
        item,
        RemovalReason.elsewhere,
        removedAt: changedAt,
      );
    }
  }

  // A change can't contain what we added after it, or haven't sent yet. Device and
  // server clocks differ, hence the margin.
  Future<Set<String>> _ownAddedItemIds(
    Transaction transaction,
    DateTime changedAt,
  ) async {
    final rows = await transaction.query(
      'outbox_commands',
      columns: ['command'],
      where: "state IN ('pending', 'in_flight') OR created_at > ?",
      whereArgs: [changedAt.subtract(_clockSkewMargin).millisecondsSinceEpoch],
    );
    final ids = <String>{};
    for (final row in rows) {
      final command = CommandEnvelope.fromBuffer(row['command'] as List<int>);
      if (command.hasAddBasketItem()) {
        ids.add(command.addBasketItem.basketItemId);
      } else if (command.hasMoveBasketItem()) {
        ids.add(command.moveBasketItem.targetBasketItemId);
      }
    }
    return ids;
  }

  Future<void> _upsertBasket(
    Transaction transaction,
    BasketSnapshot snapshot,
  ) async {
    await transaction.insert('baskets', {
      'id': snapshot.id,
      'name': snapshot.name,
      'version': snapshot.version.toInt(),
      'updated_at': DateTime.now().millisecondsSinceEpoch,
      'deleted_at': null,
      'last_synced_cursor': snapshot.version.toInt(),
      'member_count': _memberCount(snapshot.memberCount),
    }, conflictAlgorithm: ConflictAlgorithm.replace);

    await transaction.delete(
      'basket_items',
      where: 'basket_id = ?',
      whereArgs: [snapshot.id],
    );
    for (var index = 0; index < snapshot.items.length; index++) {
      final item = snapshot.items[index];
      await transaction.insert('basket_items', {
        'id': item.id,
        'basket_id': snapshot.id,
        'canonical_item_id': item.canonicalItemId,
        'name': item.name,
        'amount': item.amount,
        'display_order': index,
      });
    }
  }

  Future<void> _applyShopChange(
    Transaction transaction,
    ShopChange change,
  ) async {
    if (change.operation == ChangeOperation.CHANGE_OPERATION_DELETE) {
      await transaction.update(
        'shops',
        {'deleted_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [change.shopId],
      );
      return;
    }
    await _upsertShop(transaction, change.snapshot);
  }

  Future<void> _upsertShop(
    Transaction transaction,
    ShopSnapshot snapshot,
  ) async {
    await transaction.insert('shops', {
      'id': snapshot.id,
      'name': snapshot.name,
      'version': snapshot.version.toInt(),
      'updated_at': DateTime.now().millisecondsSinceEpoch,
      'deleted_at': null,
      'ordered_item_ids': jsonEncode(snapshot.orderedCanonicalItemIds),
      'last_synced_cursor': snapshot.version.toInt(),
      'member_count': _memberCount(snapshot.memberCount),
      'latitude': snapshot.hasLocation() ? snapshot.location.latitude : null,
      'longitude': snapshot.hasLocation() ? snapshot.location.longitude : null,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Snapshots from before member counts existed carry 0.
  static int _memberCount(int fromSnapshot) =>
      fromSnapshot > 0 ? fromSnapshot : 1;

  Future<SyncStatus> getSyncStatus() async {
    final db = await _database.database;
    final pendingCount =
        Sqflite.firstIntValue(
          await db.rawQuery(
            "SELECT COUNT(*) FROM outbox_commands WHERE state IN ('pending', 'in_flight')",
          ),
        ) ??
        0;
    return SyncStatus(
      isOnline: _connectivity.isOnline,
      isSyncing: _isSyncing,
      pendingOperations: pendingCount,
    );
  }

  Future<void> _notifySyncStatus() async {
    final status = await getSyncStatus();
    _emit(_syncStatusController, status);
  }

  static void _emit<T>(StreamController<T> controller, T event) {
    if (!controller.isClosed) controller.add(event);
  }

  void dispose() {
    _connectivitySubscription?.cancel();
    _periodicSyncTimer?.cancel();
    _syncStatusController.close();
    _dataRefreshController.close();
    _rejectionController.close();
    _authenticationFailureController.close();
  }
}

class _RetryOutcome {
  const _RetryOutcome.rebuilt(CommandEnvelope envelope)
    : rebuilt = envelope,
      satisfied = false;
  const _RetryOutcome.satisfied() : rebuilt = null, satisfied = true;
  const _RetryOutcome.abandoned() : rebuilt = null, satisfied = false;

  final CommandEnvelope? rebuilt;
  final bool satisfied;
}

class SyncStatus {
  final bool isOnline;
  final bool isSyncing;
  final int pendingOperations;

  SyncStatus({
    required this.isOnline,
    required this.isSyncing,
    required this.pendingOperations,
  });

  bool get hasPendingOperations => pendingOperations > 0;
}
