import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';
import '../services/diagnostics_log.dart';

const _mono = TextStyle(fontFamily: 'monospace', fontSize: 12);

class OutboxCheckView extends StatelessWidget {
  const OutboxCheckView({required this.log, super.key});

  final DiagnosticsLog log;

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: log, builder: (context, _) => _build());

  Widget _build() {
    final loss = log.lastOutboxLoss;
    if (loss == null) {
      return Text(
        'no lost writes detected · outbox #${log.recordedOutboxSequence ?? 0}',
        style: _mono,
      );
    }
    return Text(
      'lost writes detected ${formatDiagnosticsTime(loss.at)}: '
      'expected outbox #${loss.expected}, found #${loss.found}',
      style: _mono.copyWith(color: AppStyles.danger),
    );
  }
}

class EventLogView extends StatelessWidget {
  const EventLogView({required this.log, super.key});

  final DiagnosticsLog log;

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: log, builder: (context, _) => _build());

  Widget _build() {
    final events = log.events.reversed.toList();
    if (events.isEmpty) return const Text('No events yet');
    final text = events.map(_line).join('\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          icon: const Icon(Icons.copy),
          label: const Text('Copy log'),
          onPressed: () => Clipboard.setData(ClipboardData(text: text)),
        ),
        const SizedBox(height: 8),
        Text(text, style: _mono),
      ],
    );
  }

  static String _line(DiagnosticsEvent event) {
    final time = formatDiagnosticsTime(event.at);
    return event.detail.isEmpty
        ? '$time ${event.kind}'
        : '$time ${event.kind} ${event.detail}';
  }
}

String formatDiagnosticsTime(DateTime time) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(time.month)}-${two(time.day)} '
      '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
}
