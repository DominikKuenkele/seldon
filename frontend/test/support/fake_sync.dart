import 'package:seldon/services/sync_service.dart';

/// Never reaches a server; the lists come from the fake API.
class FakeSync implements SyncService {
  int syncs = 0;

  @override
  Stream<void> get dataRefreshStream => const Stream.empty();

  @override
  Stream<SyncRejection> get rejectionStream => const Stream.empty();

  @override
  Stream<void> get authenticationFailureStream => const Stream.empty();

  @override
  Future<bool> sync({bool force = false}) async {
    syncs++;
    return false;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
