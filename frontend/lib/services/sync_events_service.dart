import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../constants/app_constants.dart';
import 'auth_service.dart';
import 'connectivity_service.dart';
import 'sync_service.dart';

/// Keeps a WebSocket to `/sync/events` open while the app is in the
/// foreground. The server only ever says "something changed"; this service
/// reacts by running a normal [SyncService.sync], so pulling stays the only
/// data path and a missed message is harmless (the periodic fallback poll
/// and the resume sync still catch up).
class SyncEventsService {
  static final SyncEventsService _instance = SyncEventsService._internal();
  factory SyncEventsService() => _instance;
  SyncEventsService._internal();

  /// Server heartbeats arrive every 50s; missing two means the socket is dead
  /// even if the OS hasn't noticed yet.
  static const Duration _watchdogTimeout = Duration(seconds: 120);
  static const Duration _baseReconnectDelay = Duration(seconds: 1);
  static const Duration _maxReconnectDelay = Duration(seconds: 60);

  final AuthService _authService = AuthService();
  final ConnectivityService _connectivity = ConnectivityService();
  final SyncService _syncService = SyncService();

  bool _started = false;
  bool _connected = false;
  int _failedAttempts = 0;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _messageSubscription;
  StreamSubscription<bool>? _connectivitySubscription;
  Timer? _watchdog;
  Timer? _reconnectTimer;
  final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();

  /// Whether the server has accepted this client and will notify it of
  /// changes.
  bool get isConnected => _connected;
  Stream<bool> get connectionStream => _connectionController.stream;

  /// Connects (and keeps reconnecting) until [stop]. Safe to call repeatedly.
  void start() {
    if (_started) return;
    _started = true;
    _failedAttempts = 0;
    _connectivitySubscription = _connectivity.onlineStatusStream.listen((
      isOnline,
    ) {
      if (isOnline) {
        _failedAttempts = 0;
        _connect();
      } else {
        _closeChannel();
      }
    });
    _connect();
  }

  void stop() {
    _started = false;
    _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    _reconnectTimer?.cancel();
    _closeChannel();
  }

  Future<void> _connect() async {
    if (!_started || _channel != null || !_connectivity.isOnline) return;
    _reconnectTimer?.cancel();

    final sessionId = await _authService.getSessionId();
    // Re-checked: stop() or another connect may have happened meanwhile.
    if (sessionId == null || !_started || _channel != null) return;

    debugPrint('[SyncEventsService] Connecting to ${_eventsUri()}');
    final channel = WebSocketChannel.connect(_eventsUri());
    _channel = channel;
    // Connection failures also surface on the stream below; this only keeps
    // them from being reported as unhandled.
    unawaited(channel.ready.then((_) {}, onError: (_) {}));
    _messageSubscription = channel.stream.listen(
      _onMessage,
      onError: (_) => _onDisconnected(channel),
      onDone: () => _onDisconnected(channel),
    );
    channel.sink.add(jsonEncode({'type': 'auth', 'session_id': sessionId}));
    _resetWatchdog(channel);
  }

  void _onMessage(dynamic raw) {
    final channel = _channel;
    if (channel == null) return;
    _resetWatchdog(channel);

    final String? type;
    try {
      type =
          (jsonDecode(raw as String) as Map<String, dynamic>)['type']
              as String?;
    } catch (_) {
      return;
    }
    switch (type) {
      case 'ready':
        _failedAttempts = 0;
        _setConnected(true);
        // Catches anything committed between the last pull and subscribing.
        _syncService.sync();
      case 'changed':
        _syncService.sync();
      case 'heartbeat':
        break;
    }
  }

  void _onDisconnected(WebSocketChannel channel) {
    // Ignore late callbacks from a channel that was already replaced.
    if (!identical(channel, _channel)) return;
    debugPrint('[SyncEventsService] Disconnected');
    _closeChannel();
    if (!_started) return;

    final delay = _baseReconnectDelay * pow(2, min(_failedAttempts, 6)).toInt();
    _failedAttempts++;
    _reconnectTimer = Timer(
      delay > _maxReconnectDelay ? _maxReconnectDelay : delay,
      _connect,
    );
  }

  void _resetWatchdog(WebSocketChannel channel) {
    _watchdog?.cancel();
    _watchdog = Timer(_watchdogTimeout, () => _onDisconnected(channel));
  }

  void _closeChannel() {
    _watchdog?.cancel();
    _watchdog = null;
    _messageSubscription?.cancel();
    _messageSubscription = null;
    _channel?.sink.close();
    _channel = null;
    _setConnected(false);
  }

  void _setConnected(bool connected) {
    if (_connected == connected) return;
    _connected = connected;
    _syncService.liveUpdatesConnected = connected;
    _connectionController.add(connected);
  }

  Uri _eventsUri() {
    final base = Uri.parse(AppConstants.apiBaseUrl);
    return base.replace(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      path: '/sync/events',
    );
  }
}
