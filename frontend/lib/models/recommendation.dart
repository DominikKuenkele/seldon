import 'dart:convert';

class RecommendationConfig {
  final double dueFraction;
  final double maxOverdueFactor;
  final int recentDays;
  final int maxShown;

  const RecommendationConfig({
    required this.dueFraction,
    required this.maxOverdueFactor,
    required this.recentDays,
    required this.maxShown,
  });

  factory RecommendationConfig.fromJson(Map<String, dynamic> json) =>
      RecommendationConfig(
        dueFraction: (json['due_fraction'] as num).toDouble(),
        maxOverdueFactor: (json['max_overdue_factor'] as num).toDouble(),
        recentDays: json['recent_days'] as int,
        maxShown: json['max_shown'] as int,
      );
}

class ItemStats {
  final String itemId;
  final String name;
  final int purchaseDays;
  final DateTime lastPurchase;
  final double intervalDays;
  final Set<String> shopIds;

  const ItemStats({
    required this.itemId,
    required this.name,
    required this.purchaseDays,
    required this.lastPurchase,
    required this.intervalDays,
    required this.shopIds,
  });

  factory ItemStats.fromJson(Map<String, dynamic> json) => ItemStats(
    itemId: json['item_id'] as String,
    name: json['name'] as String,
    purchaseDays: json['purchase_days'] as int,
    lastPurchase: DateTime.fromMillisecondsSinceEpoch(
      json['last_purchase_ms'] as int,
    ),
    intervalDays: (json['interval_days'] as num).toDouble(),
    shopIds: {...(json['shop_ids'] as List<dynamic>).cast<String>()},
  );

  Duration get interval => Duration(
    milliseconds: (intervalDays * Duration.millisecondsPerDay).round(),
  );
}

/// `GET /items/stats`, kept as the server sent it so the cache needs no own format.
class BasketStats {
  final RecommendationConfig config;
  final List<ItemStats> items;

  const BasketStats(this.config, this.items);

  factory BasketStats.parse(String payload) {
    final json = jsonDecode(payload) as Map<String, dynamic>;
    return BasketStats(
      RecommendationConfig.fromJson(json['config'] as Map<String, dynamic>),
      [
        for (final item
            in (json['items'] as List<dynamic>).cast<Map<String, dynamic>>())
          ItemStats.fromJson(item),
      ],
    );
  }
}

class Recommendation {
  final String itemId;
  final String name;

  const Recommendation(this.itemId, this.name);
}

/// What is probably due at [shopId]: bought there before and in its learned order, not on
/// the list, not just bought, between due and long overdue, and not dismissed within the
/// last interval. Most due first.
List<Recommendation> recommend({
  required BasketStats stats,
  required String? shopId,
  required List<String> shopOrder,
  required Set<String> onList,
  required Map<String, DateTime> dismissed,
  required DateTime now,
}) {
  if (shopId == null) return const [];
  final config = stats.config;
  final ordered = shopOrder.toSet();
  final due = <(double, ItemStats)>[];
  for (final item in stats.items) {
    if (!item.shopIds.contains(shopId) ||
        !ordered.contains(item.itemId) ||
        onList.contains(item.itemId) ||
        item.intervalDays <= 0) {
      continue;
    }
    final elapsed = now.difference(item.lastPurchase);
    if (elapsed < Duration(days: config.recentDays)) continue;
    final overdue = elapsed.inMilliseconds / item.interval.inMilliseconds;
    if (overdue < config.dueFraction || overdue >= config.maxOverdueFactor) {
      continue;
    }
    final dismissedAt = dismissed[item.itemId];
    if (dismissedAt != null && now.isBefore(dismissedAt.add(item.interval))) {
      continue;
    }
    due.add((overdue, item));
  }
  due.sort((a, b) => b.$1.compareTo(a.$1));
  return [
    for (final (_, item) in due.take(config.maxShown))
      Recommendation(item.itemId, item.name),
  ];
}
