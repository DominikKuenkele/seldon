import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:seldon/models/recommendation.dart';

final now = DateTime(2026, 11, 20, 18);

String payload(List<Map<String, Object>> items, {int maxShown = 5}) =>
    jsonEncode({
      'config': {
        'due_fraction': 0.9,
        'max_overdue_factor': 3.0,
        'recent_days': 2,
        'max_shown': maxShown,
      },
      'items': items,
    });

Map<String, Object> item(
  String id, {
  required int daysAgo,
  double interval = 7,
  List<String> shops = const ['market'],
}) => {
  'item_id': id,
  'name': id,
  'purchase_days': 4,
  'last_purchase_ms': now
      .subtract(Duration(days: daysAgo))
      .millisecondsSinceEpoch,
  'interval_days': interval,
  'shop_ids': shops,
};

List<String> recommended(
  List<Map<String, Object>> items, {
  String? shop = 'market',
  List<String>? order,
  Set<String> onList = const {},
  Map<String, DateTime> dismissed = const {},
  int maxShown = 5,
}) => recommend(
  stats: BasketStats.parse(payload(items, maxShown: maxShown)),
  shopId: shop,
  shopOrder: order ?? [for (final item in items) item['item_id']! as String],
  onList: onList,
  dismissed: dismissed,
  now: now,
).map((recommendation) => recommendation.name).toList();

void main() {
  test('what is due, most due first', () {
    expect(
      recommended([
        item('milk', daysAgo: 7),
        item('eggs', daysAgo: 12),
        item('bread', daysAgo: 3),
      ]),
      ['eggs', 'milk'],
    );
  });

  test('nothing long overdue: probably not bought any more', () {
    expect(recommended([item('milk', daysAgo: 21)]), isEmpty);
    expect(recommended([item('milk', daysAgo: 20)]), ['milk']);
  });

  test('nothing just bought, even with a short interval', () {
    expect(recommended([item('rolls', daysAgo: 1, interval: 1)]), isEmpty);
  });

  test('only what was bought at the selected shop and has a place there', () {
    expect(
      recommended([
        item('milk', daysAgo: 7, shops: ['bakery']),
      ]),
      isEmpty,
    );
    expect(recommended([item('milk', daysAgo: 7)], order: []), isEmpty);
    expect(recommended([item('milk', daysAgo: 7)], shop: null), isEmpty);
  });

  test('not what is already on the list', () {
    expect(recommended([item('milk', daysAgo: 7)], onList: {'milk'}), isEmpty);
  });

  test('a dismissal holds for one interval', () {
    expect(
      recommended(
        [item('milk', daysAgo: 8)],
        dismissed: {'milk': now.subtract(const Duration(days: 1))},
      ),
      isEmpty,
    );
    expect(
      recommended(
        [item('milk', daysAgo: 15)],
        dismissed: {'milk': now.subtract(const Duration(days: 8))},
      ),
      ['milk'],
    );
  });

  test('at most as many as the server allows', () {
    expect(
      recommended([
        item('a', daysAgo: 7),
        item('b', daysAgo: 8),
        item('c', daysAgo: 9),
      ], maxShown: 2),
      ['c', 'b'],
    );
  });
}
