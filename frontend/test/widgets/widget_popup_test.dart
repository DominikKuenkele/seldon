import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/l10n/l10n.dart';
import 'package:seldon/models/item.dart';
import 'package:seldon/screens/widget_popup.dart';
import 'package:seldon/services/home_widgets.dart';

import '../support/fake_api.dart';

void main() {
  late FakeApi api;
  ListWidgetConfig? configured;
  late int closed;
  late int synced;

  setUp(() {
    api = FakeApi()
      ..baskets.addAll({'weekly': 'Weekly', 'party': 'Party'})
      ..shops.addAll({'rewe': 'Rewe', 'bakery': 'Bakery'})
      ..items.addAll({'weekly': [], 'party': []});
    configured = null;
    closed = 0;
    synced = 0;
  });

  Future<void> pumpPopup(
    WidgetTester tester,
    WidgetPopupKind kind, {
    ListWidgetConfig? config = const ListWidgetConfig(
      basketId: 'party',
      shopId: 'bakery',
    ),
    (String?, String?) remembered = (null, null),
    Future<ListWidgetConfig?> Function(int widgetId)? loadConfig,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: WidgetPopup(
          request: WidgetPopupRequest(widgetId: 7, kind: kind),
          api: api,
          loadConfig: loadConfig ?? (_) async => config,
          loadRememberedChoice: () async => remembered,
          onConfigured: (config) async => configured = config,
          afterAdd: () async => synced++,
          onClose: () => closed++,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a widget without a choice yet starts from the first entries', (
    tester,
  ) async {
    await pumpPopup(tester, WidgetPopupKind.basket, config: null);

    await tester.tap(find.text('Party'));
    await tester.pumpAndSettle();

    expect((configured?.basketId, configured?.shopId), ('party', 'rewe'));
  });

  testWidgets('a widget without a choice yet adds to the app\'s last list', (
    tester,
  ) async {
    await pumpPopup(
      tester,
      WidgetPopupKind.add,
      config: null,
      remembered: ('party', 'bakery'),
    );

    await tester.enterText(find.byType(TextField), 'Chips');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(api.items['party'], ['Chips']);
    expect(api.items['weekly'], isEmpty);
  });

  testWidgets('closes when it can\'t load', (tester) async {
    await pumpPopup(
      tester,
      WidgetPopupKind.add,
      loadConfig: (_) async => throw StateError('database closed'),
    );

    expect(find.byType(TextField), findsNothing);
    expect(closed, 1);
  });

  testWidgets('switching the list keeps the shop', (tester) async {
    await pumpPopup(tester, WidgetPopupKind.basket);

    await tester.tap(find.text('Weekly'));
    await tester.pumpAndSettle();

    expect((configured?.basketId, configured?.shopId), ('weekly', 'bakery'));
    expect(closed, 1);
  });

  testWidgets('switching the shop keeps the list', (tester) async {
    await pumpPopup(tester, WidgetPopupKind.shop);

    await tester.tap(find.text('Rewe'));
    await tester.pumpAndSettle();

    expect((configured?.basketId, configured?.shopId), ('party', 'rewe'));
  });

  testWidgets('adds to the widget\'s list and stays open for the next', (
    tester,
  ) async {
    await pumpPopup(tester, WidgetPopupKind.add);

    await tester.enterText(find.byType(TextField), 'Flour #500g');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(api.items['party'], ['Flour']);
    expect(api.amounts['Flour'], '500g');
    expect(api.items['weekly'], isEmpty);
    expect(synced, 1);
    expect(closed, 0);
    expect(find.byType(TextField), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '',
    );
  });

  testWidgets('asks for a list first when the widget\'s list is gone', (
    tester,
  ) async {
    await pumpPopup(
      tester,
      WidgetPopupKind.add,
      config: const ListWidgetConfig(basketId: 'deleted', shopId: 'bakery'),
    );

    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Weekly'));
    await tester.pumpAndSettle();

    expect((configured?.basketId, configured?.shopId), ('weekly', 'bakery'));
    expect(api.items['weekly'], isEmpty);
  });

  testWidgets('opens the keyboard only once the window is shown', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await pumpPopup(tester, WidgetPopupKind.add);
    bool focused() =>
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus;
    expect(focused(), isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(focused(), isTrue);
  });

  testWidgets('adds a picked suggestion', (tester) async {
    api.searchResults = [Item(id: 'milk-id', name: 'Milk')];
    await pumpPopup(tester, WidgetPopupKind.add);

    await tester.enterText(find.byType(TextField), 'Mi');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Milk'));
    await tester.pumpAndSettle();

    expect(api.items['party'], ['Milk']);
  });

  testWidgets('the field keeps the keyboard while suggestions come and go', (
    tester,
  ) async {
    api.searchResults = [Item(id: 'milk-id', name: 'Milk')];
    await pumpPopup(tester, WidgetPopupKind.add);
    final field = tester.state(find.byType(EditableText));

    await tester.enterText(find.byType(TextField), 'Mi');
    await tester.pumpAndSettle();
    expect(find.text('Milk'), findsOneWidget);
    expect(tester.state(find.byType(EditableText)), same(field));

    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(EditableText)), same(field));
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('a tap beside the popup closes it', (tester) async {
    await pumpPopup(tester, WidgetPopupKind.shop);

    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    expect(closed, 1);
    expect(configured, isNull);
  });

  testWidgets('back fades the popup out, then closes it', (tester) async {
    await pumpPopup(tester, WidgetPopupKind.basket);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(closed, 0);
    await tester.pumpAndSettle();

    expect(closed, 1);
    expect(configured, isNull);
  });
}
