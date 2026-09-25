import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

abstract interface class OnlineStatus {
  bool get isOnline;
  Stream<bool> get onlineStatusStream;
  Future<void> initialize();
}

class ConnectivityService implements OnlineStatus {
  static final ConnectivityService _instance = ConnectivityService._internal();
  factory ConnectivityService() => _instance;
  ConnectivityService._internal();

  final Connectivity _connectivity = Connectivity();
  final StreamController<bool> _onlineStatusController =
      StreamController<bool>.broadcast();

  bool _isOnline = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  @override
  Stream<bool> get onlineStatusStream => _onlineStatusController.stream;

  @override
  bool get isOnline => _isOnline;

  @override
  Future<void> initialize() async {
    final result = await _connectivity.checkConnectivity();
    _updateOnlineStatus(result);

    _connectivitySubscription = _connectivity.onConnectivityChanged.listen((
      List<ConnectivityResult> result,
    ) {
      _updateOnlineStatus(result);
    });
  }

  void _updateOnlineStatus(List<ConnectivityResult> results) {
    final isOnline = results.any((result) => result != ConnectivityResult.none);
    if (isOnline == _isOnline) return;
    _isOnline = isOnline;
    _onlineStatusController.add(isOnline);
  }

  void dispose() {
    _connectivitySubscription?.cancel();
    _onlineStatusController.close();
  }

  Future<void> forceCheck() async {
    final result = await _connectivity.checkConnectivity();
    _updateOnlineStatus(result);
  }
}
