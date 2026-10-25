import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'auth_service.dart';
import 'connectivity_service.dart';
import 'profile_service.dart';
import 'sync_service.dart';
import 'server_config.dart';

/// Only pokes: pulling stays the only data path, so missed messages are harmless.
class SyncEventsService {
  static final SyncEventsService _instance = SyncEventsService._internal();
  factory SyncEventsService() => _instance;
  SyncEventsService._internal();

  /// Heartbeats come every 50s; missing two means the socket is dead.
  static const Duration _watchdogTimeout = Duration(seconds: 120);
  static const Duration _baseReconnectDelay = Duration(seconds: 1);
  static const Duration _maxReconnectDelay = Duration(seconds: 60);

  final AuthService _authService = AuthService();
  final ConnectivityService _connectivity = ConnectivityService();
  final SyncService _syncService = SyncService();

  bool _started = false;
  int _connectAttempt = 0;
  AppLifecycleListener? _lifecycleListener;
  bool _connected = false;
  int _failedAttempts = 0;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _messageSubscription;
  StreamSubscription<bool>? _connectivitySubscription;
  Timer? _watchdog;
  Timer? _reconnectTimer;
  final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();

  bool get isConnected => _connected;
  Stream<bool> get connectionStream => _connectionController.stream;

  /// Runs while the app is visible, whichever screen shows.
  void initialize() {
    if (_lifecycleListener != null) return;
    _lifecycleListener = AppLifecycleListener(onShow: start, onHide: stop);
    AuthService.sessionChanges.listen((_) => _reconnect());
    start();
  }

  void _reconnect() {
    if (!_started) return;
    _reconnectTimer?.cancel();
    _failedAttempts = 0;
    _closeChannel();
    _connect();
  }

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
    final attempt = ++_connectAttempt;

    final token = await _authService.sessionToken();
    // stop() or another connect may have run meanwhile, possibly with a newer token.
    if (token == null ||
        !_started ||
        _channel != null ||
        attempt != _connectAttempt) {
      return;
    }

    final channel = WebSocketChannel.connect(_eventsUri());
    _channel = channel;
    // Failures also arrive on the stream; this only keeps them from being unhandled.
    unawaited(channel.ready.then((_) {}, onError: (_) {}));
    _messageSubscription = channel.stream.listen(
      _onMessage,
      onError: (_) => _onDisconnected(channel),
      onDone: () => _onDisconnected(channel),
    );
    channel.sink.add(jsonEncode({'type': 'auth', 'token': token}));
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
        // Catches anything changed between the last fetch and subscribing.
        _syncService.sync();
        refreshProfile();
      case 'changed':
        _syncService.sync();
      case 'profile_changed':
        refreshProfile();
      case 'heartbeat':
        break;
    }
  }

  void _onDisconnected(WebSocketChannel channel) {
    // A late callback from an already replaced channel.
    if (!identical(channel, _channel)) return;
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
    final base = Uri.parse(ServerConfig.apiUrl);
    return base.replace(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      path: '${base.path}/sync/events',
    );
  }
}
