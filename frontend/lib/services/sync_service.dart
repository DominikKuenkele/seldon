import 'dart:async';
import 'dart:convert';

// ignore: depend_on_referenced_packages
import 'package:fixnum/fixnum.dart';
import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../constants/app_constants.dart';
import '../generated/shopping_sync.pb.dart';
import 'auth_service.dart';
import 'connectivity_service.dart';
import 'database.dart';

const _uuid = Uuid();

/// A command the server refused to apply (e.g. a stale `expected_version`
/// because another device changed the entity first, or a validation error).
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

/// Drives the offline-first sync loop: pushes pending commands from the
/// local outbox to the server, then pulls authoritative changes and applies
/// them to the SQLite replica tables.
///
/// Push and pull always run per-batch: outbox commands are individually
/// acknowledged or rejected (never bulk-cleared), and pulled changes are
/// applied together with the cursor advance in a single transaction.
class SyncService {
  static final SyncService _instance = SyncService._internal();
  factory SyncService() => _instance;
  SyncService._internal();

  static const int _pushBatchSize = 200;
  static const int _pullBatchSize = 500;
  static const Duration _baseBackoff = Duration(seconds: 5);
  static const Duration _maxBackoff = Duration(minutes: 5);

  /// While the live-updates socket is connected, the server announces
  /// changes, so polling only runs as a rare safety net.
  static const Duration _fallbackPollInterval = Duration(minutes: 5);
  static const int _maxRebaseRetries = 5;

  final String baseUrl = AppConstants.apiBaseUrl;
  final DatabaseService _database = DatabaseService();
  final ConnectivityService _connectivity = ConnectivityService();
  final AuthService _authService = AuthService();

  bool _isSyncing = false;
  bool _syncAgainRequested = false;
  int _consecutiveFailures = 0;
  DateTime? _nextRetryAt;
  DateTime? _lastSuccessfulSyncAt;

  /// Set by `SyncEventsService` while the server is notifying this client of
  /// changes; stretches the periodic poll to [_fallbackPollInterval].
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

  /// Fires whenever the local replica is updated by a pull. The UI should
  /// reload from replica tables when this emits.
  Stream<void> get dataRefreshStream => _dataRefreshController.stream;

  /// Fires whenever the server rejects a queued command (e.g. version
  /// conflict). The UI can surface these to the user.
  Stream<SyncRejection> get rejectionStream => _rejectionController.stream;

  Stream<void> get authenticationFailureStream =>
      _authenticationFailureController.stream;

  Future<void> initialize() async {
    await _connectivity.initialize();

    _connectivitySubscription = _connectivity.onlineStatusStream.listen((
      isOnline,
    ) {
      // Connectivity just came back: this is a strong signal, so retry now
      // regardless of any backoff from prior failures.
      if (isOnline) sync(force: true);
    });

    _periodicSyncTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_connectivity.isOnline && !_liveUpdatesCoverPolling) sync();
    });

    if (_connectivity.isOnline) {
      await sync();
    }
  }

  /// Triggers an immediate sync attempt. Safe to call after every locally
  /// queued command; a no-op while offline, already syncing, or backing off
  /// after repeated failures (unless [force] is set).
  Future<bool> sync({bool force = false}) async {
    if (_isSyncing) {
      // A mutation raced an in-flight sync: that sync's pull may already be
      // building its snapshot without this new local change, so it can't be
      // relied on to carry it. Coalesce into one more run right after the
      // current one finishes, instead of silently dropping this request.
      _syncAgainRequested = true;
      return false;
    }
    // Claimed synchronously, with no `await` between the check above and
    // this assignment — otherwise two calls arriving close together (e.g.
    // the periodic timer and a post-mutation call) could both observe
    // `_isSyncing == false` during the first `await` below and both end up
    // running `_pushLoop`/`_pull` at the same time.
    _isSyncing = true;
    try {
      if (!_connectivity.isOnline) return false;
      final nextRetryAt = _nextRetryAt;
      if (!force &&
          nextRetryAt != null &&
          DateTime.now().isBefore(nextRetryAt)) {
        return false;
      }

      final sessionId = await _authService.getSessionId();
      if (sessionId == null) return false;

      _notifySyncStatus();
      final pushed = await _push(sessionId);
      final succeeded = pushed && await _pull(sessionId);
      _recordAttemptResult(succeeded);
      return succeeded;
    } finally {
      _isSyncing = false;
      _notifySyncStatus();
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

  /// Resets or grows the backoff window based on whether the last attempt
  /// succeeded, so repeated failures (offline, server errors) back off
  /// instead of hammering the network/battery every 30s.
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

  /// Pushes pending outbox commands in ordered batches. Returns false if a
  /// batch could not be delivered (offline, unauthorized, or server error),
  /// leaving remaining commands pending for the next attempt. Any rejections
  /// collected along the way are always reconciled before returning.
  Future<bool> _push(String sessionId) async {
    final rejections = <SyncRejection>[];
    try {
      return await _pushLoop(sessionId, rejections);
    } finally {
      if (rejections.isNotEmpty) {
        await _reconcileRejections(sessionId, rejections);
      }
    }
  }

  Future<bool> _pushLoop(
    String sessionId,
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
        response = await http.post(
          Uri.parse('$baseUrl/sync'),
          headers: {
            'Content-Type': 'application/x-protobuf',
            'x-session-id': sessionId,
          },
          body: request.writeToBuffer(),
        );
      } catch (_) {
        await _revertInFlight(db);
        return false;
      }

      if (response.statusCode != 200) {
        await _revertInFlight(db);
        if (response.statusCode == 401) await _handleUnauthorized();
        return false;
      }

      final pushResponse = PushCommandsResponse.fromBuffer(response.bodyBytes);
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

  /// A rejected command means the local optimistic mutation it applied no
  /// longer matches the server's state (e.g. a stale version after a
  /// concurrent edit on another device). There's no per-entity "refetch"
  /// endpoint, so the simplest correct fix is to drop the local replica
  /// cache entirely and rebuild it from cursor 0 — the change log always
  /// contains full snapshots, so this reconstructs authoritative state.
  ///
  /// A `version_conflict` on one queued command also drags down every
  /// command queued after it for the same basket/shop, since each one's
  /// `expected_version` was chained off the previous command's assumed
  /// (never actually applied) bump — not because those later commands are
  /// themselves in genuine conflict. Once the replica reflects authoritative
  /// state again, `_rebaseVersionConflicts` rebuilds those specific
  /// commands against it and requeues them, so a real user action isn't
  /// silently lost just because it happened to be queued behind one.
  Future<void> _reconcileRejections(
    String sessionId,
    List<SyncRejection> rejections,
  ) async {
    for (final rejection in rejections) {
      _rejectionController.add(rejection);
    }
    final db = await _database.database;
    await db.transaction((transaction) async {
      await transaction.delete('basket_items');
      await transaction.delete('baskets');
      await transaction.delete('shops');
      await transaction.insert('sync_state', {
        'key': 'server_cursor',
        'value': 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
    await _pull(sessionId);
    if (await _rebaseVersionConflicts(db)) {
      // Rebased commands are back in the outbox as 'pending'; coalesce
      // into one more sync pass right after this one finishes.
      _syncAgainRequested = true;
    }
  }

  /// Rebuilds and requeues outbox commands that were rejected with
  /// `version_conflict` against the just-reconciled, authoritative local
  /// state. Only `version_conflict` is retried this way — every other
  /// rejection code (validation errors, not-found, etc.) is a genuine,
  /// non-transient problem that rebuilding the command can't fix, and
  /// retrying it would just loop. Capped by `retry_count` (already tracked
  /// per outbox row) so a sustained edit war between devices can't retry
  /// forever. Returns whether anything was requeued.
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
          // The reconciled snapshot already reflects what this command was
          // trying to achieve (e.g. another device already removed/deleted
          // the same target) — nothing left to retry.
          await transaction.update(
            'outbox_commands',
            {'state': 'acknowledged'},
            where: 'sequence = ?',
            whereArgs: [row['sequence']],
          );
        }
        // Otherwise abandoned (e.g. the basket/shop itself is gone): leave
        // the row as its original terminal 'rejected' state.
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
      case CommandEnvelope_Command.consumeBasketItem:
        return _rebuildConsumeBasketItem(transaction, original);
      case CommandEnvelope_Command.deleteBasket:
        return _rebuildDeleteBasket(transaction, original);
      case CommandEnvelope_Command.deleteShop:
        return _rebuildDeleteShop(transaction, original);
      case CommandEnvelope_Command.createBasket:
      case CommandEnvelope_Command.createShop:
      case CommandEnvelope_Command.notSet:
        // CreateBasket/CreateShop carry no expected_version and so never
        // get version_conflict in the first place.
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
        'canonical_item_id': '',
        'name': add.itemName,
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

  Future<void> _revertInFlight(Database db) async {
    await db.update('outbox_commands', {
      'state': 'pending',
    }, where: "state = 'in_flight'");
  }

  Future<void> _handleUnauthorized() async {
    await _authService.invalidateSession();
    _authenticationFailureController.add(null);
  }

  /// Pulls authoritative changes since the last known server cursor and
  /// applies them to the replica tables, advancing the cursor atomically
  /// with each applied batch.
  Future<bool> _pull(String sessionId) async {
    final db = await _database.database;
    var hasMore = true;
    while (hasMore) {
      final cursor = await _serverCursor(db);
      final request = PullChangesRequest(
        afterCursor: Int64(cursor),
        limit: _pullBatchSize,
      );

      http.Response response;
      try {
        response = await http.post(
          Uri.parse('$baseUrl/sync/changes'),
          headers: {
            'Content-Type': 'application/x-protobuf',
            'x-session-id': sessionId,
          },
          body: request.writeToBuffer(),
        );
      } catch (_) {
        return false;
      }

      if (response.statusCode != 200) {
        if (response.statusCode == 401) await _handleUnauthorized();
        return false;
      }

      final pullResponse = PullChangesResponse.fromBuffer(response.bodyBytes);
      if (pullResponse.changes.isEmpty) return true;

      await db.transaction((transaction) async {
        for (final change in pullResponse.changes) {
          await _applyChange(transaction, change);
        }
        await transaction.insert('sync_state', {
          'key': 'server_cursor',
          'value': pullResponse.nextCursor.toInt(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      });

      _dataRefreshController.add(null);
      hasMore = pullResponse.hasMore;
    }
    return true;
  }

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
        await _applyBasketChange(transaction, change.basket);
      case ChangeEnvelope_Change.shop:
        await _applyShopChange(transaction, change.shop);
      case ChangeEnvelope_Change.notSet:
        break;
    }
  }

  Future<void> _applyBasketChange(
    Transaction transaction,
    BasketChange change,
  ) async {
    if (change.operation == ChangeOperation.CHANGE_OPERATION_DELETE) {
      await transaction.update(
        'baskets',
        {'deleted_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [change.basketId],
      );
      return;
    }

    final snapshot = change.snapshot;
    await transaction.insert('baskets', {
      'id': snapshot.id,
      'name': snapshot.name,
      'version': snapshot.version.toInt(),
      'updated_at': DateTime.now().millisecondsSinceEpoch,
      'deleted_at': null,
      'last_synced_cursor': change.version.toInt(),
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

    final snapshot = change.snapshot;
    await transaction.insert('shops', {
      'id': snapshot.id,
      'name': snapshot.name,
      'version': snapshot.version.toInt(),
      'updated_at': DateTime.now().millisecondsSinceEpoch,
      'deleted_at': null,
      'ordered_item_ids': jsonEncode(snapshot.orderedCanonicalItemIds),
      'last_synced_cursor': change.version.toInt(),
      'member_count': _memberCount(snapshot.memberCount),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Snapshots written before member counts existed carry 0; there's always
  /// at least the recipient.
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
    _syncStatusController.add(status);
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

/// Outcome of rebuilding a rejected command against reconciled local state:
/// either a corrected [CommandEnvelope] to requeue, confirmation that the
/// command's goal is already satisfied, or that retrying it makes no sense.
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
