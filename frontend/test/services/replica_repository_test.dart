import 'package:flutter_test/flutter_test.dart';
import 'package:seldon/models/basket.dart';
import 'package:seldon/services/replica_repository.dart';

BasketItem _item(String itemId, String canonicalItemId, {String? name}) {
  return BasketItem(
    itemId: itemId,
    name: name ?? itemId,
    canonicalItemId: canonicalItemId,
  );
}

void main() {
  group('applyShopOrder', () {
    test('returns items unchanged when the shop has no learned order yet', () {
      final items = [_item('a', 'milk'), _item('b', 'bread')];

      expect(applyShopOrder(items, []), same(items));
    });

    test('fully re-sorts items that are all present in the order', () {
      final milk = _item('a', 'milk');
      final bread = _item('b', 'bread');
      final eggs = _item('c', 'eggs');

      final result = applyShopOrder(
        [milk, bread, eggs],
        ['eggs', 'milk', 'bread'],
      );

      expect(result, [eggs, milk, bread]);
    });

    test('appends items missing from the order at the end, in original relative order', () {
      final milk = _item('a', 'milk');
      final candles = _item('b', 'candles'); // never bought at this shop
      final bread = _item('c', 'bread');
      final matches = _item('d', 'matches'); // never bought at this shop

      final result = applyShopOrder(
        [milk, candles, bread, matches],
        ['bread', 'milk'],
      );

      expect(result, [bread, milk, candles, matches]);
    });

    test(
      'treats an offline-unresolved item (empty canonicalItemId) as unordered',
      () {
        final milk = _item('a', 'milk');
        final unresolved = _item('b', '');

        final result = applyShopOrder([unresolved, milk], ['milk']);

        expect(result, [milk, unresolved]);
      },
    );
  });

  group('countInShopOrder', () {
    final milk = _item('a', 'milk');
    final bread = _item('b', 'bread');
    final candles = _item('c', 'candles');
    final unresolved = _item('d', '');

    test('counts the items the shop has learned a position for', () {
      expect(
        countInShopOrder(
          [bread, milk, candles, unresolved],
          ['bread', 'milk', 'eggs'],
        ),
        2,
      );
    });

    test(
      'is zero without a learned order and all when everything is in it',
      () {
        expect(countInShopOrder([milk, bread], []), 0);
        expect(countInShopOrder([milk, bread], ['bread', 'milk']), 2);
      },
    );
  });
}
