import 'package:flutter_test/flutter_test.dart';
import 'package:seldon/models/basket_metadata.dart';
import 'package:seldon/models/shop_metadata.dart';
import 'package:seldon/services/api_service.dart';
import 'package:seldon/services/location_source.dart';
import 'package:seldon/services/shop_location_service.dart';
import 'package:seldon/services/shopping_lists.dart';

import '../support/fakes.dart';

const market = GeoPoint(52.5200, 13.4050);

/// About [meters] north of [from].
GeoPoint north(GeoPoint from, double meters) =>
    GeoPoint(from.latitude + meters / 111195, from.longitude);

ShopMetadata shop(String id, [GeoPoint? location]) =>
    ShopMetadata(id: id, name: id, location: location);

class FakeSource implements LocationSource {
  bool permitted = true;
  GeoPoint? position;
  double accuracy = 10;
  int reads = 0;

  @override
  Future<bool> hasPermission() async => permitted;

  @override
  Future<bool> requestPermission() async => permitted;

  @override
  Future<PositionFix?> currentPosition({required double accurateTo}) async {
    reads++;
    final point = position;
    return point == null ? null : PositionFix(point, accuracy, DateTime.now());
  }

  @override
  Stream<PositionFix> watchPosition() => const Stream.empty();
}

class ListsApi implements ApiService {
  List<ShopMetadata> shops = [];

  @override
  Future<List<ShopMetadata>> listShops() async => shops;

  @override
  Future<List<BasketMetadata>> listBaskets() async => [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('matchShop', () {
    test('finds the shop whose area holds the position', () {
      final shops = [shop('far', north(market, 5000)), shop('market', market)];

      expect(matchShop(north(market, 100), shops)?.id, 'market');
    });

    test('matches nothing outside every area', () {
      final shops = [shop('market', market)];

      expect(matchShop(north(market, 400), shops), isNull);
    });

    test('the edge of the radius counts as inside', () {
      final shops = [shop('market', market)];

      expect(matchShop(north(market, shopRadiusMeters - 1), shops), isNotNull);
      expect(matchShop(north(market, shopRadiusMeters + 5), shops), isNull);
    });

    test('overlapping areas go to the closest centre', () {
      final shops = [
        shop('farther', north(market, 120)),
        shop('closer', north(market, 20)),
      ];

      expect(matchShop(market, shops)?.id, 'closer');
    });

    test('ignores shops without a location', () {
      expect(matchShop(market, [shop('plain')]), isNull);
    });
  });

  group('check', () {
    late ListsApi api;
    late InMemoryKeyValueStore storage;
    late ShoppingLists lists;
    late FakeSource source;
    late ShopLocationService service;

    setUp(() async {
      api = ListsApi()
        ..shops = [
          shop('home'),
          shop('market', market),
          shop('bakery', north(market, 1000)),
        ];
      storage = InMemoryKeyValueStore();
      lists = ShoppingLists(api: api, storage: storage);
      await lists.reload();
      source = FakeSource();
      service = ShopLocationService(lists, source: source);
    });

    tearDown(() => lists.dispose());

    test('arriving at a shop selects it', () async {
      source.position = north(market, 50);

      await service.check();

      expect(lists.currentShop?.id, 'market');
    });

    test('outside every area nothing changes', () async {
      lists.selectShop('bakery');
      lists.clearManualShopChoice();
      source.position = const GeoPoint(48.1, 11.5);

      await service.check();

      expect(lists.currentShop?.id, 'bakery');
    });

    test('a manual choice wins while the user stays in an area', () async {
      source.position = market;
      lists.selectShop('home');

      await service.check();

      expect(lists.currentShop?.id, 'home');
    });

    test(
      'a manual choice survives until the user has left every area',
      () async {
        lists.selectShop('home');
        source.position = market;
        await service.check();
        expect(lists.currentShop?.id, 'home');

        source.position = const GeoPoint(48.1, 11.5);
        await service.check();
        expect(lists.currentShop?.id, 'home');
        expect(lists.hasManualShopChoice, isFalse);

        source.position = market;
        await service.check();
        expect(lists.currentShop?.id, 'market');
      },
    );

    test('a new session starts without a manual choice', () async {
      lists.selectShop('home');

      final restarted = ShoppingLists(api: api, storage: storage);
      addTearDown(restarted.dispose);
      await restarted.reload();
      source.position = market;
      await ShopLocationService(restarted, source: source).check();

      expect(restarted.currentShop?.id, 'market');
    });

    test('without permission nothing is read or changed', () async {
      source
        ..permitted = false
        ..position = market;
      lists.selectShop('home');

      await service.check();

      expect(source.reads, 0);
      expect(lists.currentShop?.id, 'home');
      expect(lists.hasManualShopChoice, isTrue);
    });

    test('a fix rougher than a shop area changes nothing', () async {
      lists.selectShop('home');
      source.accuracy = 300;

      source.position = const GeoPoint(48.1, 11.5);
      await service.check();
      expect(lists.hasManualShopChoice, isTrue);

      lists.clearManualShopChoice();
      source.position = market;
      await service.check();
      expect(lists.currentShop?.id, 'home');
    });

    test('without a fix the manual choice stays', () async {
      lists.selectShop('home');
      source.position = null;

      await service.check();

      expect(lists.hasManualShopChoice, isTrue);
    });
  });
}
