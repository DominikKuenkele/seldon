import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:seldon/l10n/app_localizations.dart';
import 'package:seldon/l10n/app_localizations_de.dart';
import 'package:seldon/l10n/app_localizations_en.dart';
import 'package:seldon/models/basket.dart';
import 'package:seldon/models/basket_metadata.dart';
import 'package:seldon/models/shop_metadata.dart';
import 'package:seldon/services/home_widgets.dart';

const config = ListWidgetConfig(basketId: 'weekly', shopId: 'rewe');

Map<String, Object> content(
  AppLocalizations l10n, {
  String languageTag = 'en',
  String? basketName = 'Weekly',
  String? shopName = 'Rewe',
  List<BasketItem> items = const [],
  List<String> shopOrder = const [],
  DateTime? syncedAt,
  DateTime? now,
}) => listWidgetContent(
  l10n: l10n,
  languageTag: languageTag,
  config: config,
  basketName: basketName,
  shopName: shopName,
  items: items,
  shopOrder: shopOrder,
  syncedAt: syncedAt,
  now: now ?? syncedAt,
);

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('de-DE');
  });

  final en = AppLocalizationsEn();
  final de = AppLocalizationsDe();

  test('names list and shop and keeps the items in their order', () {
    final widget = content(
      en,
      items: [
        BasketItem(itemId: 'b', name: 'Bananas', canonicalItemId: 'x'),
        BasketItem(
          itemId: 'm',
          name: 'Milk',
          amount: '2',
          canonicalItemId: 'y',
        ),
      ],
      syncedAt: DateTime(2026, 10, 31, 10, 42),
    );

    expect(widget['basketName'], 'Weekly');
    expect(widget['shopName'], 'Rewe');
    expect(widget['basketId'], 'weekly');
    expect(widget['shopId'], 'rewe');
    expect(widget['items'], [
      {'id': 'b', 'name': 'Bananas', 'amount': ''},
      {'id': 'm', 'name': 'Milk', 'amount': '2'},
    ]);
    expect(widget['asOf'], 'As of 10:42');
    expect(widget['emptyText'], 'All done');
  });

  test('counts the items the shop has a learned place for', () {
    final widget = content(
      en,
      items: [
        BasketItem(itemId: 'b', name: 'Bananas', canonicalItemId: 'x'),
        BasketItem(itemId: 'c', name: 'Coffee', canonicalItemId: 'z'),
      ],
      shopOrder: ['x', 'y'],
    );

    expect(widget['sortedCount'], 1);
    expect(widget['unsortedLabel'], 'Not sorted yet');
  });

  test('is in the app\'s language', () {
    final widget = content(
      de,
      languageTag: 'de-DE',
      syncedAt: DateTime(2026, 10, 31, 9, 5),
    );

    expect(widget['asOf'], 'Stand 09:05');
    expect(widget['emptyText'], 'Alles erledigt');
  });

  test('says so when its list or shop is gone, and links nowhere', () {
    final widget = content(
      en,
      shopName: null,
      items: [BasketItem(itemId: 'b', name: 'Bananas', canonicalItemId: 'x')],
    );

    expect(widget['basketId'], 'weekly');
    expect(widget['shopId'], '');
    expect(widget['shopName'], 'No Shop');
    expect(widget['items'], isEmpty);
    expect(widget['emptyText'], 'This list or shop no longer exists');
  });

  test('names the day of an older sync', () {
    final now = DateTime(2026, 10, 31, 9, 0);

    expect(
      content(en, syncedAt: DateTime(2026, 10, 29, 14, 3), now: now)['asOf'],
      'As of Thu 14:03',
    );
    expect(
      content(
        de,
        languageTag: 'de-DE',
        syncedAt: DateTime(2026, 10, 2, 14, 3),
        now: now,
      )['asOf'],
      'Stand 2. Okt. 14:03',
    );
  });

  test('has no time before the first sync', () {
    expect(content(en)['asOf'], '');
  });

  group('a new widget', () {
    final baskets = [
      BasketMetadata(id: 'weekly', name: 'Weekly'),
      BasketMetadata(id: 'party', name: 'Party'),
    ];
    final shops = [
      ShopMetadata(id: 'rewe', name: 'Rewe'),
      ShopMetadata(id: 'bakery', name: 'Bakery'),
    ];

    ListWidgetConfig? pick({String? basket, String? shop}) =>
        defaultListWidgetConfig(
          baskets: baskets,
          shops: shops,
          rememberedBasketId: basket,
          rememberedShopId: shop,
        );

    test('shows what the app last showed', () {
      final config = pick(basket: 'party', shop: 'bakery')!;

      expect((config.basketId, config.shopId), ('party', 'bakery'));
    });

    test('falls back to the first entries', () {
      final config = pick(basket: 'deleted')!;

      expect((config.basketId, config.shopId), ('weekly', 'rewe'));
    });

    test('waits for a list and a shop', () {
      expect(
        defaultListWidgetConfig(
          baskets: baskets,
          shops: const [],
          rememberedBasketId: null,
          rememberedShopId: null,
        ),
        isNull,
      );
      expect(listWidgetPlaceholder(en)['emptyText'], en.widgetSetupNeedsData);
    });
  });

  test('the configuration survives being stored', () {
    final restored = ListWidgetConfig.fromJson(config.toJson())!;

    expect((restored.basketId, restored.shopId), ('weekly', 'rewe'));
    expect(ListWidgetConfig.fromJson(null), isNull);
  });

  test('a tap on the widget names list and shop', () {
    final launch = WidgetLaunch.parse(
      Uri.parse('seldon-widget://open?basket=weekly&shop=rewe'),
    )!;

    expect((launch.basketId, launch.shopId), ('weekly', 'rewe'));
    expect(WidgetLaunch.parse(Uri.parse('seldon-widget://open')), isNull);
    expect(WidgetLaunch.parse(Uri.parse('https://example.test/open')), isNull);
    expect(WidgetLaunch.parse(null), isNull);
  });

  test('a popup names its widget and what to show', () {
    final request = WidgetPopupRequest.parse(
      Uri.parse('seldon-widget://popup?widget=7&show=add'),
    )!;

    expect((request.widgetId, request.kind), (7, WidgetPopupKind.add));
    expect(
      WidgetPopupRequest.parse(
        Uri.parse('seldon-widget://popup?widget=7&show=nothing'),
      ),
      isNull,
    );
    expect(
      WidgetPopupRequest.parse(Uri.parse('seldon-widget://popup?show=shop')),
      isNull,
    );
    expect(
      WidgetPopupRequest.parse(Uri.parse('seldon-widget://open?widget=7')),
      isNull,
    );
  });

  group('publishing', () {
    test('runs one at a time and joins a run that is still waiting', () async {
      final runs = CoalescedRuns();
      final started = <int>[];
      final first = Completer<void>();
      var count = 0;
      Future<void> task() async {
        started.add(++count);
        if (count == 1) await first.future;
      }

      final a = runs.run(task);
      await pumpEventQueue();
      final b = runs.run(task);
      final c = runs.run(task);
      expect(started, [1]);

      first.complete();
      await Future.wait([a, b, c]);

      expect(started, [1, 2]);
      expect(identical(b, c), isTrue);
    });

    test('a failed run doesn\'t stop the next', () async {
      final runs = CoalescedRuns();
      await expectLater(
        runs.run(() async => throw StateError('boom')),
        throwsStateError,
      );

      var ran = false;
      await runs.run(() async => ran = true);

      expect(ran, isTrue);
    });

    test('unchanged content is not saved again', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final stored = <String, Object?>{};
      var saves = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('home_widget'), (
            call,
          ) async {
            final arguments = call.arguments as Map;
            switch (call.method) {
              case 'getWidgetData':
                return stored[arguments['id']];
              case 'saveWidgetData':
                saves++;
                stored[arguments['id'] as String] = arguments['data'];
                return true;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(const MethodChannel('home_widget'), null),
      );

      expect(await saveWidgetContent(7, content(en)), isTrue);
      expect(await saveWidgetContent(7, content(en)), isFalse);
      expect(await saveWidgetContent(7, content(de)), isTrue);
      expect(saves, 2);
    });
  });
}
