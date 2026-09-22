import 'dart:async';
import 'dart:convert';

// ignore: depend_on_referenced_packages
import 'package:fixnum/fixnum.dart';
import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';

import '../constants/app_constants.dart';
import '../generated/shopping_sync.pb.dart';
import 'auth_service.dart';
import 'connectivity_service.dart';
import 'database.dart';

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

  final String baseUrl = AppConstants.apiBaseUrl;
  final DatabaseService _database = DatabaseService();
  final ConnectivityService _connectivity = ConnectivityService();
  final AuthService _authService = AuthService();

  bool _isSyncing = false;
  int _consecutiveFailures = 0;
  DateTime? _nextRetryAt;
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
      if (_connectivity.isOnline) sync();
    });

    if (_connectivity.isOnline) {
      await sync();
    }
  }

  /// Triggers an immediate sync attempt. Safe to call after every locally
  /// queued command; a no-op while offline, already syncing, or backing off
  /// after repeated failures (unless [force] is set).
  Future<bool> sync({bool force = false}) async {
    if (_isSyncing) return false;
    if (!_connectivity.isOnline) return false;
    final nextRetryAt = _nextRetryAt;
    if (!force && nextRetryAt != null && DateTime.now().isBefore(nextRetryAt)) {
      return false;
    }

    final sessionId = await _authService.getSessionId();
    if (sessionId == null) return false;

    _isSyncing = true;
    _notifySyncStatus();
    try {
      final pushed = await _push(sessionId);
      final succeeded = pushed && await _pull(sessionId);
      _recordAttemptResult(succeeded);
      return succeeded;
    } finally {
      _isSyncing = false;
      _notifySyncStatus();
    }
  }

  /// Resets or grows the backoff window based on whether the last attempt
  /// succeeded, so repeated failures (offline, server errors) back off
  /// instead of hammering the network/battery every 30s.
  void _recordAttemptResult(bool succeeded) {
    if (succeeded) {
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
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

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
