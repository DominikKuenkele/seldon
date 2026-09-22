import 'package:flutter/material.dart';

import '../services/sync_service.dart';

class SyncStatusIndicator extends StatefulWidget {
  const SyncStatusIndicator({super.key});

  @override
  State<SyncStatusIndicator> createState() => _SyncStatusIndicatorState();
}

class _SyncStatusIndicatorState extends State<SyncStatusIndicator> {
  final SyncService _syncService = SyncService();
  SyncStatus? _status;

  @override
  void initState() {
    super.initState();
    _loadStatus();
    _syncService.syncStatusStream.listen((status) {
      if (mounted) {
        setState(() {
          _status = status;
        });
      }
    });
  }

  Future<void> _loadStatus() async {
    final status = await _syncService.getSyncStatus();
    if (mounted) {
      setState(() {
        _status = status;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_status == null) return const SizedBox.shrink();

    final status = _status!;

    // Only show if there are pending operations or currently syncing
    if (!status.hasPendingOperations && !status.isSyncing) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: _getBackgroundColor(status),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (status.isSyncing)
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          else
            Icon(
              status.isOnline ? Icons.cloud_queue : Icons.cloud_off,
              size: 14,
              color: Colors.white,
            ),
          const SizedBox(width: 6),
          Text(
            _getStatusText(status),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Color _getBackgroundColor(SyncStatus status) {
    if (status.isSyncing) return Colors.blue;
    if (!status.isOnline) return Colors.orange;
    return Colors.grey;
  }

  String _getStatusText(SyncStatus status) {
    if (status.isSyncing) {
      return 'Syncing...';
    }
    if (!status.isOnline) {
      return '${status.pendingOperations} pending';
    }
    return '${status.pendingOperations} queued';
  }
}
