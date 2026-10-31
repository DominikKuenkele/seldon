import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/l10n/l10n.dart';
import 'package:seldon/models/whats_new.dart';
import 'package:seldon/services/whats_new_service.dart';
import 'package:seldon/widgets/whats_new_sheet.dart';

import '../support/fakes.dart';

WhatsNewEntry entry(String title, WhatsNewAction action) => WhatsNewEntry(
  icon: 'restore',
  action: action,
  texts: {
    'en': WhatsNewText(title, 'English text'),
    'de': WhatsNewText('$title (de)', 'Deutscher Text'),
  },
);

void main() {
  final releases = [
    WhatsNewRelease(5, [
      entry('Recently removed', WhatsNewAction.recentlyRemoved),
    ]),
    WhatsNewRelease(4, [
      entry('Widget', WhatsNewAction.none),
      entry('Settings', WhatsNewAction.settings),
    ]),
  ];

  Future<List<WhatsNewAction>> pump(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    bool Function(WhatsNewAction)? canRun,
  }) async {
    final run = <WhatsNewAction>[];
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: WhatsNewSheet(
            releases: releases,
            canRun: canRun ?? (_) => true,
            onAction: run.add,
          ),
        ),
      ),
    );
    return run;
  }

  testWidgets(
    'lists every entry, newest release first, in the app\'s language',
    (tester) async {
      await pump(tester, locale: const Locale('de'));

      final titles = tester
          .widgetList<ListTile>(find.byType(ListTile))
          .map((tile) => (tile.title! as Text).data);
      expect(titles, ['Recently removed (de)', 'Widget (de)', 'Settings (de)']);
      expect(find.text('Neuigkeiten'), findsOneWidget);
    },
  );

  testWidgets('offers a button only for what can be opened right now', (
    tester,
  ) async {
    final run = await pump(
      tester,
      canRun: (action) => action != WhatsNewAction.recentlyRemoved,
    );

    expect(find.text('Show me'), findsOneWidget);
    await tester.tap(find.text('Show me'));

    expect(run, [WhatsNewAction.settings]);
  });

  testWidgets(
    'the button shows while something is unread, until its sheet closes',
    (tester) async {
      final storage = InMemoryKeyValueStore();
      await storage.write('whats_new_seen_code', '3');
      final service = WhatsNewService(
        storage: storage,
        currentCode: 4,
        loadReleases: () async => '''
        {"entries": [{"release": "1.1.0+4", "icon": "edit", "action": "none",
          "en": {"title": "Four", "text": "."}, "de": {"title": "Vier", "text": "."}}]}
      ''',
      );
      final opened = Completer<void>();
      final shown = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: WhatsNewButton(
              service: service,
              onOpen: (releases) {
                shown.addAll(releases.map((release) => release.code));
                return opened.future;
              },
            ),
          ),
        ),
      );
      expect(find.byType(FloatingActionButton), findsNothing);

      await service.load(existingUser: true);
      await tester.pump();
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pump();
      expect(shown, [4]);
      expect(find.byType(FloatingActionButton), findsOneWidget);

      opened.complete();
      await tester.pumpAndSettle();
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(await storage.read('whats_new_seen_code'), '4');
    },
  );
}
