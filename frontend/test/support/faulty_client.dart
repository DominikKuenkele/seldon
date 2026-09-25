import 'dart:async';

import 'package:http/http.dart' as http;

sealed class Fault {}

class Unreachable extends Fault {}

class ResponseLost extends Fault {}

class ServerAnswers extends Fault {
  ServerAnswers(this.statusCode);
  final int statusCode;
}

class GarbledResponse extends Fault {}

class Held extends Fault {
  final Completer<void> _reached = Completer();
  final Completer<void> _release = Completer();

  Future<void> get reached => _reached.future;
  void release() => _release.complete();
}

class FaultyClient extends http.BaseClient {
  final http.Client _inner = http.Client();
  final Map<String, List<Fault>> _faults = {};
  int _inFlight = 0;
  int maxConcurrentRequests = 0;

  void failNext(String path, Fault fault) =>
      _faults.putIfAbsent(path, () => []).add(fault);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    _inFlight++;
    if (_inFlight > maxConcurrentRequests) maxConcurrentRequests = _inFlight;
    try {
      final queued = _faults[path];
      final fault = (queued == null || queued.isEmpty)
          ? null
          : queued.removeAt(0);
      switch (fault) {
        case null:
          return await _inner.send(request);
        case Unreachable():
          throw http.ClientException('unreachable', request.url);
        case ResponseLost():
          await (await _inner.send(request)).stream.drain<void>();
          throw http.ClientException('connection reset', request.url);
        case ServerAnswers(:final statusCode):
          return http.StreamedResponse(Stream.value([]), statusCode);
        case GarbledResponse():
          await (await _inner.send(request)).stream.drain<void>();
          return http.StreamedResponse(Stream.value([0xff, 0xff, 0xff]), 200);
        case Held():
          fault._reached.complete();
          await fault._release.future;
          return await _inner.send(request);
      }
    } finally {
      _inFlight--;
    }
  }
}
