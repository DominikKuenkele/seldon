import 'package:flutter/foundation.dart';

import '../models/debug_info.dart';
import 'auth_service.dart';
import 'database.dart';

/// Whether the current user may see debug information (`users.is_debug`
/// server-side) and whether they've switched debug mode on. The server
/// enforces access to `/debug/*` on its own — this only drives the UI.
class DebugService extends ChangeNotifier {
  static final DebugService _instance = DebugService._internal();
  factory DebugService() => _instance;
  DebugService._internal();

  final AuthService _authService = AuthService();
  final DatabaseService _database = DatabaseService();

  bool _isDebugUser = false;
  bool _enabled = false;

  bool get isDebugUser => _isDebugUser;
  bool get enabled => _isDebugUser && _enabled;

  Future<void> refresh() async {
    _isDebugUser = await _authService.fetchIsDebug();
    _enabled = await _authService.readFlag(AuthService.debugModeKey);
    notifyListeners();
  }

  Future<void> toggle() async {
    _enabled = !_enabled;
    notifyListeners();
    await _authService.writeFlag(AuthService.debugModeKey, _enabled);
  }

  Future<LocalSyncInfo> localSyncInfo() async {
    final db = await _database.database;
    final cursorRows = await db.query(
      'sync_state',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['server_cursor'],
    );
    final outboxRows = await db.rawQuery(
      'SELECT state, COUNT(*) AS count FROM outbox_commands GROUP BY state',
    );
    return LocalSyncInfo(
      serverCursor: cursorRows.isEmpty ? 0 : cursorRows.first['value'] as int,
      outboxByState: {
        for (final row in outboxRows)
          row['state'] as String: row['count'] as int,
      },
    );
  }
}
