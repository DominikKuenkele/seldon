import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:sqflite/sqflite.dart';

import 'diagnostics_store.dart';

class DiagnosticsEvent {
  DiagnosticsEvent(this.at, this.kind, this.detail);

  final DateTime at;
  final String kind;
  final String detail;

  factory DiagnosticsEvent.fromJson(Map<String, dynamic> json) =>
      DiagnosticsEvent(
        DateTime.fromMillisecondsSinceEpoch(json['t'] as int),
        json['k'] as String,
        json['d'] as String,
      );

  Map<String, Object> toJson() => {
    't': at.millisecondsSinceEpoch,
    'k': kind,
    'd': detail,
  };
}

class OutboxLoss {
  OutboxLoss({required this.at, required this.expected, required this.found});

  final DateTime at;
  final int expected;
  final int found;

  factory OutboxLoss.fromJson(Map<String, dynamic> json) => OutboxLoss(
    at: DateTime.fromMillisecondsSinceEpoch(json['t'] as int),
    expected: json['expected'] as int,
    found: json['found'] as int,
  );

  Map<String, Object> toJson() => {
    't': at.millisecondsSinceEpoch,
    'expected': expected,
    'found': found,
  };
}

class DiagnosticsLog extends ChangeNotifier {
  static final DiagnosticsLog _instance = DiagnosticsLog.withStore(
    platformDiagnosticsStore(),
  );
  factory DiagnosticsLog() => _instance;

  DiagnosticsLog.withStore(this._store) : _events = _load(_store);

  static const int maxEvents = 300;
  static const String _eventsKey = 'seldon.diagnostics.events';
  static const String _outboxSequenceKey = 'seldon.diagnostics.outbox_sequence';
  static const String _schemaVersionKey = 'seldon.diagnostics.schema_version';
  static const String _lossKey = 'seldon.diagnostics.outbox_loss';

  final DiagnosticsStore _store;
  final List<DiagnosticsEvent> _events;
  AppLifecycleListener? _lifecycleListener;
  bool _persistScheduled = false;

  List<DiagnosticsEvent> get events => List.unmodifiable(_events);

  int? get recordedOutboxSequence => _readInt(_outboxSequenceKey);

  OutboxLoss? get lastOutboxLoss {
    final raw = _store.read(_lossKey);
    if (raw == null) return null;
    try {
      return OutboxLoss.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      return null;
    }
  }

  void record(String kind, [String detail = '']) {
    _events.add(DiagnosticsEvent(DateTime.now(), kind, detail));
    if (_events.length > maxEvents) {
      _events.removeRange(0, _events.length - maxEvents);
    }
    _schedulePersist();
    notifyListeners();
  }

  /// Only for commands whose transaction has committed.
  void recordQueued(int sequence, String description) {
    record('queued', '#$sequence $description');
    if (sequence > (recordedOutboxSequence ?? 0)) {
      _store.write(_outboxSequenceKey, '$sequence');
    }
  }

  void watchLifecycle() {
    _lifecycleListener ??= AppLifecycleListener(
      onShow: () => record('show'),
      onHide: () => record('hide'),
    );
  }

  /// Call once at start, before anything queues commands.
  Future<void> checkOutbox(Database db) async {
    final found = await outboxSequence(db);
    final schemaVersion = await db.getVersion();
    final expected = recordedOutboxSequence;
    final recordedSchemaVersion = _readInt(_schemaVersionKey);
    record('start', 'outbox #$found, schema $schemaVersion');
    if (recordedSchemaVersion != null &&
        schemaVersion < recordedSchemaVersion) {
      record('downgraded', 'schema $recordedSchemaVersion to $schemaVersion');
    } else if (expected != null && expected > found) {
      final loss = OutboxLoss(
        at: DateTime.now(),
        expected: expected,
        found: found,
      );
      _store.write(_lossKey, jsonEncode(loss.toJson()));
      record('outbox_loss', 'expected #$expected, found #$found');
    }
    _store.write(_outboxSequenceKey, '$found');
    _store.write(_schemaVersionKey, '$schemaVersion');
  }

  void _schedulePersist() {
    if (_persistScheduled) return;
    _persistScheduled = true;
    scheduleMicrotask(() {
      _persistScheduled = false;
      _store.write(
        _eventsKey,
        jsonEncode([for (final event in _events) event.toJson()]),
      );
    });
  }

  int? _readInt(String key) => int.tryParse(_store.read(key) ?? '');

  /// AUTOINCREMENT keeps the highest id after deletes: lower only after lost writes.
  static Future<int> outboxSequence(DatabaseExecutor db) async =>
      Sqflite.firstIntValue(
        await db.rawQuery(
          "SELECT seq FROM sqlite_sequence WHERE name = 'outbox_commands'",
        ),
      ) ??
      0;

  static List<DiagnosticsEvent> _load(DiagnosticsStore store) {
    final raw = store.read(_eventsKey);
    if (raw == null) return [];
    try {
      return [
        for (final json in jsonDecode(raw) as List<dynamic>)
          DiagnosticsEvent.fromJson(json as Map<String, dynamic>),
      ];
    } on Object {
      return [];
    }
  }
}
