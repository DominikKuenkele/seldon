import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

class ConnectivityService {
  static final ConnectivityService _instance = ConnectivityService._internal();
  factory ConnectivityService() => _instance;
  ConnectivityService._internal();

  final Connectivity _connectivity = Connectivity();
  final StreamController<bool> _onlineStatusController =
      StreamController<bool>.broadcast();

  bool _isOnline = false; // Start offline until proven online
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  Stream<bool> get onlineStatusStream => _onlineStatusController.stream;
  bool get isOnline {
    print(
      '[ConnectivityService] isOnline getter called, returning: $_isOnline',
    );
    return _isOnline;
  }

  Future<void> initialize() async {
    print('[ConnectivityService] Initializing...');
    // Check initial connectivity and wait for result
    final result = await _connectivity.checkConnectivity();
    print('[ConnectivityService] Initial connectivity: $result');
    _updateOnlineStatus(result);
    print('[ConnectivityService] isOnline = $_isOnline');

    // Listen for connectivity changes
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen((
      List<ConnectivityResult> result,
    ) {
      print('[ConnectivityService] Connectivity changed: $result');
      _updateOnlineStatus(result);
      print('[ConnectivityService] isOnline = $_isOnline');
    });
  }

  void _updateOnlineStatus(List<ConnectivityResult> results) {
    final wasOnline = _isOnline;

    // Consider offline if: empty results OR all results are 'none'
    // Consider online if: at least one result is not 'none'
    final newOnlineStatus =
        results.isNotEmpty &&
        results.any((result) => result != ConnectivityResult.none);

    print('[ConnectivityService] _updateOnlineStatus:');
    print('  results: $results');
    print('  wasOnline: $wasOnline');
    print('  newOnlineStatus: $newOnlineStatus');
    print('  hasListener: ${_onlineStatusController.hasListener}');

    _isOnline = newOnlineStatus;

    // Notify listeners on status change
    if (wasOnline != _isOnline) {
      print(
        '[ConnectivityService] *** STATUS CHANGED *** Notifying listeners: $_isOnline',
      );
      _onlineStatusController.add(_isOnline);
    } else {
      print('[ConnectivityService] No status change, not notifying');
    }
  }

  void dispose() {
    _connectivitySubscription?.cancel();
    _onlineStatusController.close();
  }

  /// Manually refresh connectivity status (useful for testing)
  Future<void> forceCheck() async {
    print('[ConnectivityService] Force checking connectivity...');
    final result = await _connectivity.checkConnectivity();
    print('[ConnectivityService] Force check result: $result');
    _updateOnlineStatus(result);
  }
}
