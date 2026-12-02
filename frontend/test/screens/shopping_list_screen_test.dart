import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/constants/app_theme.dart';
import 'package:seldon/l10n/l10n.dart';
import 'package:seldon/screens/shopping_list_screen.dart';
import 'package:seldon/services/auth_service.dart';
import 'package:seldon/services/shopping_lists.dart';
import 'package:seldon/services/whats_new_service.dart';
import 'package:seldon/widgets/onboarding.dart';
import 'package:seldon/widgets/shopping_item_card.dart';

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

  group('the add field', () {
    bool focused(WidgetTester tester) =>
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus;

    testWidgets('is focused in the tap itself, before any frame', (
      tester,
    ) async {
      await pumpScreen(tester);
      expect(focused(tester), isFalse);

      await tester.tap(find.text('+'));

      expect(focused(tester), isTrue);
    });

    testWidgets('is focused in the tap on an item name', (tester) async {
      await pumpScreen(tester);

      await tester.tap(find.text('Milk'));

      expect(focused(tester), isTrue);
    });

    testWidgets('collapsing unfocuses and clears it', (tester) async {
      await pumpScreen(tester);
      await tester.tap(find.text('+'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Tomat');

      await tester.tap(find.text('Bread'));
      await tester.pumpAndSettle();

      expect(focused(tester), isFalse);
      expect(fieldText(tester), isEmpty);
      expect(find.text('+'), findsOneWidget);
    });

    testWidgets('while collapsed is not hit-testable nor in semantics', (
      tester,
    ) async {
      await pumpScreen(tester);

      expect(find.byType(TextField).hitTestable(), findsNothing);
      expect(find.bySemanticsLabel('Add'), findsNothing);
    });
  });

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
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('an emptied field changes nothing', (tester) async {
      await pumpScreen(tester);
      await tester.tap(find.text('Milk'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(api.amounts['Milk'], '1l');
      expect(tester.testTextInput.isVisible, isFalse);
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

      expect(tester.testTextInput.isVisible, isFalse);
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

  group('recommendations', () {
    setUp(() {
      api.orders['market'] = ['Milk', 'Eggs', 'Bread'];
      api.statsPayload = jsonEncode({
        'config': {
          'due_fraction': 0.9,
          'max_overdue_factor': 3.0,
          'recent_days': 2,
          'max_shown': 5,
        },
        'items': [
          {
            'item_id': 'Eggs',
            'name': 'Eggs',
            'purchase_days': 4,
            'last_purchase_ms': DateTime.now()
                .subtract(const Duration(days: 7))
                .millisecondsSinceEpoch,
            'interval_days': 7.0,
            'shop_ids': ['market'],
          },
        ],
      });
    });

    Finder card(String name) => find.ancestor(
      of: find.text(name),
      matching: find.byType(ShoppingItemCard),
    );

    Future<void> switchOn(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Recommendations'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'the toggle shows what is due in its place, and hides it again',
      (tester) async {
        await pumpScreen(tester);
        expect(find.text('Eggs'), findsNothing);

        await switchOn(tester);
        final top = [
          for (final name in ['Bread', 'Eggs', 'Milk'])
            tester.getCenter(find.text(name)).dy,
        ];
        expect(top, orderedEquals([...top]..sort()), reason: 'drawn upwards');

        await switchOn(tester);
        expect(find.text('Eggs'), findsNothing);
      },
    );

    testWidgets('while off, a dot says there would be something', (
      tester,
    ) async {
      await pumpScreen(tester);
      expect(find.byKey(ShoppingListScreen.recommendationsDotKey), findsOne);

      await switchOn(tester);
      expect(
        find.byKey(ShoppingListScreen.recommendationsDotKey),
        findsNothing,
      );
    });

    testWidgets('no dot without anything due', (tester) async {
      api.statsPayload = null;
      await pumpScreen(tester);

      expect(
        find.byKey(ShoppingListScreen.recommendationsDotKey),
        findsNothing,
      );
    });

    testWidgets('switched on with nothing due, it says why', (tester) async {
      api.statsPayload = api.statsPayload!.replaceFirst(
        RegExp(r'"items":\[.*\]'),
        '"items":[]',
      );
      await pumpScreen(tester);

      await switchOn(tester);

      expect(find.textContaining('Nothing to recommend yet'), findsOneWidget);
    });

    testWidgets('switched on without statistics yet, it says so', (
      tester,
    ) async {
      api.statsPayload = null;
      await pumpScreen(tester);

      await switchOn(tester);

      expect(find.textContaining('could reach the server'), findsOneWidget);
    });

    testWidgets('switched on with something due, it says nothing', (
      tester,
    ) async {
      await pumpScreen(tester);

      await switchOn(tester);

      expect(find.textContaining('Nothing to recommend yet'), findsNothing);
    });

    testWidgets('ticked off, it is bought', (tester) async {
      await pumpScreen(tester);
      await switchOn(tester);

      await tester.tap(
        find
            .descendant(of: card('Eggs'), matching: find.byType(DecoratedBox))
            .at(1),
      );
      // Shown ticked for a moment before it slides away, as on the list.
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(api.bought, ['Eggs']);
    });

    testWidgets('deleted, it is dismissed and not put on the list', (
      tester,
    ) async {
      await pumpScreen(tester);
      await switchOn(tester);

      await tester.tap(
        find.descendant(of: card('Eggs'), matching: find.text('×')),
      );
      await tester.pumpAndSettle();

      expect(api.dismissed.keys, ['Eggs']);
      expect(api.items['home'], ['Milk', 'Bread']);
      expect(find.text('Eggs'), findsNothing);
    });

    testWidgets('tapped, it becomes a normal entry', (tester) async {
      await pumpScreen(tester);
      await switchOn(tester);

      await tester.tap(find.text('Eggs'));
      await tester.pumpAndSettle();

      expect(api.items['home'], ['Milk', 'Bread', 'Eggs']);
      expect(api.bought, isEmpty);
    });
  });

  group('selecting items', () {
    final selectionBar = find.byKey(const ValueKey('selection-bar'));
    final markers = find.byKey(const ValueKey('selection-marker'));

    Future<void> select(WidgetTester tester, String name) async {
      await tester.longPress(find.text(name));
      await tester.pumpAndSettle();
    }

    testWidgets('a long press starts it, and the bar takes the pills\' place', (
      tester,
    ) async {
      await pumpScreen(tester);
      final milkTop = tester.getTopLeft(find.text('Milk')).dy;

      await select(tester, 'Milk');

      expect(selectionBar, findsOneWidget);
      expect(find.text('1 selected'), findsOneWidget);
      expect(markers, findsNWidgets(2));
      expect(find.text('×').hitTestable(), findsNothing);
      expect(find.text('Home'), findsNothing);
      expect(tester.getTopLeft(find.text('Milk')).dy, milkTop);
    });

    testWidgets('taps select more and deselect, the last one ends it', (
      tester,
    ) async {
      await pumpScreen(tester);
      await select(tester, 'Milk');

      await tester.tap(find.text('Bread'));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isFalse);

      await tester.tap(find.text('Bread'));
      await tester.tap(find.text('Milk'));
      await tester.pumpAndSettle();
      expect(selectionBar, findsNothing);
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('back and the cancel button end it', (tester) async {
      await pumpScreen(tester);
      await select(tester, 'Milk');

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(selectionBar, findsNothing);

      await select(tester, 'Milk');
      await tester.tap(find.byTooltip('Cancel selection'));
      await tester.pumpAndSettle();
      expect(selectionBar, findsNothing);
      expect(api.items['home'], ['Milk', 'Bread']);
    });

    testWidgets('an item being ticked off can\'t be selected', (tester) async {
      await pumpScreen(tester);

      await tester.tap(
        find
            .descendant(
              of: find.ancestor(
                of: find.text('Milk'),
                matching: find.byType(ShoppingItemCard),
              ),
              matching: find.byType(DecoratedBox),
            )
            .at(1),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.longPress(find.text('Milk'));
      await tester.pump();

      expect(selectionBar, findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets(
      'an item removed meanwhile is forgotten, also if it comes back',
      (tester) async {
        await pumpScreen(tester);
        final lists = tester
            .widget<ShoppingListScreen>(find.byType(ShoppingListScreen))
            .lists!;
        await select(tester, 'Milk');

        api.items['home'] = ['Bread'];
        await lists.reload();
        await tester.pumpAndSettle();
        expect(selectionBar, findsNothing);

        api.items['home'] = ['Milk', 'Bread'];
        await lists.reload();
        await tester.pumpAndSettle();
        expect(selectionBar, findsNothing);
        expect(markers, findsNothing);
      },
    );

    testWidgets(
      'move offers the other baskets, and the toast shows the target',
      (tester) async {
        api.baskets['party'] = 'Party';
        await pumpScreen(tester);
        await select(tester, 'Milk');
        await tester.tap(find.text('Bread'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Move'));
        await tester.pumpAndSettle();
        expect(find.text('Move 2 items to…'), findsOneWidget);
        expect(find.text('Home'), findsNothing);
        await tester.tap(find.text('Party'));
        await tester.pumpAndSettle();

        expect(api.items['home'], isEmpty);
        expect(api.items['party'], ['Milk', 'Bread']);
        expect(selectionBar, findsNothing);
        expect(find.text('2 items moved to Party'), findsOneWidget);

        await tester.tap(find.text('Show'));
        await tester.pumpAndSettle();
        expect(find.text('Party'), findsOneWidget);
        expect(find.text('Milk'), findsOneWidget);
      },
    );

    testWidgets('delete removes the selected items', (tester) async {
      await pumpScreen(tester);
      await select(tester, 'Bread');

      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();

      expect(api.items['home'], ['Milk']);
      expect(selectionBar, findsNothing);
    });

    testWidgets('deleting more than can be put back asks first', (
      tester,
    ) async {
      api.items['home'] = [for (var i = 0; i < 11; i++) 'Item $i'];
      await tester.binding.setSurfaceSize(const Size(400, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await pumpScreen(tester);
      await select(tester, 'Item 0');
      for (var i = 1; i < 11; i++) {
        await tester.tap(find.text('Item $i'));
      }
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete 11 items?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(api.items['home'], hasLength(11));

      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(api.items['home'], isEmpty);
    });
  });
}
