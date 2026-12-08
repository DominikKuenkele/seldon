import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/services/diagnostics_log.dart';
import 'package:seldon/services/diagnostics_store.dart';
import 'package:seldon/services/local_command_repository.dart';
import 'package:seldon/widgets/diagnostics_view.dart';

import '../support/fakes.dart';

Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ),
);

void main() {
  late DiagnosticsLog log;

  setUp(() => log = DiagnosticsLog.withStore(InMemoryDiagnosticsStore()));

  testWidgets('shows the outbox sequence while nothing was lost', (
    tester,
  ) async {
    await pump(tester, OutboxCheckView(log: log));

    expect(find.text('no lost writes detected · outbox #0'), findsOneWidget);
  });

  testWidgets('shows a detected loss', (tester) async {
    final store = InMemoryDiagnosticsStore();
    final before = DiagnosticsLog.withStore(store);
    await tester.runAsync(() async {
      await LocalCommandRepository(
        database: newInMemoryDatabase(),
        diagnostics: before,
      ).createBasket('Weekly', deviceId: 'test-device');
      await before.checkOutbox(await newInMemoryDatabase().database);
    });

    await pump(tester, OutboxCheckView(log: before));

    expect(find.textContaining('expected outbox #1, found #0'), findsOneWidget);
  });

  testWidgets('lists events newest first and copies them', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      },
    );
    log.record('start', 'outbox #0');
    log.record('queued', '#1 addBasketItem 1234abcd');

    await pump(tester, EventLogView(log: log));
    final text = tester.widget<Text>(find.textContaining('queued')).data!;
    await tester.tap(find.text('Copy log'));

    final lines = text.split('\n');
    expect(lines.first, endsWith('queued #1 addBasketItem 1234abcd'));
    expect(lines.last, endsWith('start outbox #0'));
    expect(copied, text);
  });

  testWidgets('shows events logged while it is open', (tester) async {
    await pump(tester, EventLogView(log: log));
    log.record('offline', 'none');
    await tester.pump();

    expect(find.textContaining('offline none'), findsOneWidget);
  });

  testWidgets('says when there is nothing logged yet', (tester) async {
    await pump(tester, EventLogView(log: log));

    expect(find.text('No events yet'), findsOneWidget);
  });
}
