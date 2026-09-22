import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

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
    debugPrint(
      '[ConnectivityService] isOnline getter called, returning: $_isOnline',
    );
    return _isOnline;
  }

  Future<void> initialize() async {
    debugPrint('[ConnectivityService] Initializing...');
    // Check initial connectivity and wait for result
    final result = await _connectivity.checkConnectivity();
    debugPrint('[ConnectivityService] Initial connectivity: $result');
    _updateOnlineStatus(result);
    debugPrint('[ConnectivityService] isOnline = $_isOnline');

    // Listen for connectivity changes
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen((
      List<ConnectivityResult> result,
    ) {
      debugPrint('[ConnectivityService] Connectivity changed: $result');
      _updateOnlineStatus(result);
      debugPrint('[ConnectivityService] isOnline = $_isOnline');
    });
  }

  void _updateOnlineStatus(List<ConnectivityResult> results) {
    final wasOnline = _isOnline;

    // Consider offline if: empty results OR all results are 'none'
    // Consider online if: at least one result is not 'none'
    final newOnlineStatus =
        results.isNotEmpty &&
        results.any((result) => result != ConnectivityResult.none);

    debugPrint('[ConnectivityService] _updateOnlineStatus:');
    debugPrint('  results: $results');
    debugPrint('  wasOnline: $wasOnline');
    debugPrint('  newOnlineStatus: $newOnlineStatus');
    debugPrint('  hasListener: ${_onlineStatusController.hasListener}');

    _isOnline = newOnlineStatus;

    // Notify listeners on status change
    if (wasOnline != _isOnline) {
      debugPrint(
        '[ConnectivityService] *** STATUS CHANGED *** Notifying listeners: $_isOnline',
      );
      _onlineStatusController.add(_isOnline);
    } else {
      debugPrint('[ConnectivityService] No status change, not notifying');
    }
  }

  void dispose() {
    _connectivitySubscription?.cancel();
    _onlineStatusController.close();
  }

  /// Manually refresh connectivity status (useful for testing)
  Future<void> forceCheck() async {
    debugPrint('[ConnectivityService] Force checking connectivity...');
    final result = await _connectivity.checkConnectivity();
    debugPrint('[ConnectivityService] Force check result: $result');
    _updateOnlineStatus(result);
  }
}
