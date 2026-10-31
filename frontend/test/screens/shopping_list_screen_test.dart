import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/constants/app_theme.dart';
import 'package:seldon/l10n/l10n.dart';
import 'package:seldon/screens/shopping_list_screen.dart';
import 'package:seldon/services/auth_service.dart';
import 'package:seldon/services/shopping_lists.dart';
import 'package:seldon/services/whats_new_service.dart';
import 'package:seldon/widgets/onboarding.dart';

import '../support/fake_api.dart';
import '../support/fake_sync.dart';
import '../support/fakes.dart';

const _whatsNew = '''
{"entries": [{"release": "1.2.0+4", "icon": "group", "action": "basketSheet",
  "en": {"title": "Sharing", "text": "From the basket sheet."},
  "de": {"title": "Teilen", "text": "Aus dem Korb."}}]}
''';

void main() {
  late FakeApi api;

  setUp(() {
    Onboarding.tutorialSeen.isSet = true;
    api = FakeApi()
      ..baskets['home'] = 'Home'
      ..shops['market'] = 'Market'
      ..items['home'] = ['Milk', 'Bread']
      ..amounts['Milk'] = '1l';
  });

  Future<void> pumpScreen(WidgetTester tester, {int seenCode = 4}) async {
    final whatsNewStorage = InMemoryKeyValueStore();
    await whatsNewStorage.write('whats_new_seen_code', '$seenCode');
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: ShoppingListScreen(
          api: api,
          auth: AuthService(
            baseUrl: 'http://server',
            storage: InMemoryKeyValueStore(),
            database: newInMemoryDatabase(),
          ),
          sync: FakeSync(),
          lists: ShoppingLists(api: api, storage: InMemoryKeyValueStore()),
          whatsNew: WhatsNewService(
            storage: whatsNewStorage,
            loadReleases: () async => _whatsNew,
            currentCode: 4,
          ),
          loadProfile: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  String fieldText(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!.text;

  group('editing an item', () {
    testWidgets('a tap on its name opens the field with its amount', (
      tester,
    ) async {
      await pumpScreen(tester);

      await tester.tap(find.text('Milk'));
      await tester.pumpAndSettle();

      expect(fieldText(tester), 'Milk #1l');
      expect(tester.testTextInput.isVisible, isTrue);
    });

    testWidgets('submitting sets the new amount and closes the field', (
      tester,
    ) async {
      await pumpScreen(tester);
      await tester.tap(find.text('Milk'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Milk #2l');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(api.amounts['Milk'], '2l');
      expect(api.items['home'], ['Milk', 'Bread']);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('an emptied field changes nothing', (tester) async {
      await pumpScreen(tester);
      await tester.tap(find.text('Milk'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(api.amounts['Milk'], '1l');
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('with the field already open, a tap on an item closes it', (
      tester,
    ) async {
      await pumpScreen(tester);
      await tester.tap(find.text('+'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Tomat');

      await tester.tap(find.text('Bread'));
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      expect(api.amounts, {'Milk': '1l'});
    });
  });

  group('what\'s new', () {
    testWidgets('the button shows after an update and opens what\'s new', (
      tester,
    ) async {
      await pumpScreen(tester, seenCode: 3);

      await tester.tap(find.byTooltip('What\'s new'));
      await tester.pumpAndSettle();
      expect(find.text('Sharing'), findsOneWidget);

      await tester.tap(find.text('Show me'));
      await tester.pumpAndSettle();

      expect(find.text('Sharing'), findsNothing);
      expect(find.text('Select Basket'), findsOneWidget);
      expect(find.byTooltip('What\'s new'), findsNothing);
    });

    testWidgets('no button without an update', (tester) async {
      await pumpScreen(tester);

      expect(find.byTooltip('What\'s new'), findsNothing);
    });
  });
}
