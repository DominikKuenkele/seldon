import 'dart:math' as math;

import 'debug_info.dart';

class OrderedPair {
  final int earlier;
  final int later;

  final double agreeing;
  final double opposing;

  /// Only pairs of two positioned items can contradict the order; unordered
  /// items merely sit at the end.
  final bool ordered;

  const OrderedPair(
    this.earlier,
    this.later,
    this.agreeing,
    this.opposing, {
    this.ordered = true,
  });

  bool get isConflict => ordered && opposing > 0;

  /// The order goes against the majority of history for this pair.
  bool get isReversed => isConflict && opposing > agreeing;

  double get strength => math.max(agreeing, opposing);
}

class Relation {
  final int node;
  final double outgoing;
  final double incoming;

  const Relation(this.node, this.outgoing, this.incoming);
}

class NodeRelations {
  final List<Relation> before;
  final List<Relation> after;
  final List<Relation> conflicts;

  const NodeRelations({
    required this.before,
    required this.after,
    required this.conflicts,
  });
}

class OrderingGraph {
  final List<GraphNode> order;
  final List<OrderedPair> pairs;
  final int edges;
  final double maxStrength;
  final double conflicts;

  OrderingGraph._(
    this.order,
    this.pairs,
    this.edges,
    this.maxStrength,
    this.conflicts,
  );

  factory OrderingGraph.from(ShopGraph graph) {
    final order = graph.nodes;
    final index = {for (var i = 0; i < order.length; i++) order[i].itemId: i};
    final weights = <(int, int), double>{};
    for (final edge in graph.edges) {
      final before = index[edge.beforeItemId];
      final after = index[edge.afterItemId];
      if (before == null || after == null || before == after) continue;
      weights[(before, after)] = edge.weight;
    }
    final pairs = <OrderedPair>[];
    final seen = <(int, int)>{};
    var maxStrength = 0.0;
    for (final (before, after) in weights.keys) {
      final earlier = math.min(before, after);
      final later = math.max(before, after);
      if (!seen.add((earlier, later))) continue;
      final pair = OrderedPair(
        earlier,
        later,
        weights[(earlier, later)] ?? 0,
        weights[(later, earlier)] ?? 0,
        ordered: order[later].position != null,
      );
      pairs.add(pair);
      maxStrength = math.max(maxStrength, pair.strength);
    }
    pairs.sort((a, b) => a.strength.compareTo(b.strength));
    return OrderingGraph._(
      order,
      pairs,
      weights.length,
      maxStrength,
      graph.conflicts,
    );
  }

  int get length => order.length;

  double relativeStrength(double weight) =>
      maxStrength == 0 ? 0 : weight / maxStrength;

  bool isOrdered(int node) => order[node].position != null;

  String name(int node) {
    final itemId = order[node].itemId;
    return order[node].displayName ??
        (itemId.length > 8 ? itemId.substring(0, 8) : itemId);
  }

  /// Pairs at least `fraction` of the strongest one, weakest first, so
  /// stronger ones are painted on top.
  List<OrderedPair> visible(double fraction, {bool conflictsOnly = false}) {
    final minimum = maxStrength * fraction;
    return [
      for (final pair in pairs)
        if (pair.strength >= minimum && (!conflictsOnly || pair.isConflict))
          pair,
    ];
  }

  NodeRelations relations(int node, {int limit = 5}) {
    final before = <Relation>[];
    final after = <Relation>[];
    final conflicts = <(Relation, double)>[];
    for (final pair in pairs) {
      if (pair.earlier != node && pair.later != node) continue;
      final relation = pair.earlier == node
          ? Relation(pair.later, pair.agreeing, pair.opposing)
          : Relation(pair.earlier, pair.opposing, pair.agreeing);
      if (relation.outgoing > relation.incoming) after.add(relation);
      if (relation.incoming > relation.outgoing) before.add(relation);
      if (pair.isConflict) conflicts.add((relation, pair.opposing));
    }
    double net(Relation r) => (r.outgoing - r.incoming).abs();
    return NodeRelations(
      before: (before..sort((a, b) => net(b).compareTo(net(a))))
          .take(limit)
          .toList(),
      after: (after..sort((a, b) => net(b).compareTo(net(a))))
          .take(limit)
          .toList(),
      conflicts: [
        for (final (relation, _)
            in conflicts..sort((a, b) => b.$2.compareTo(a.$2)))
          relation,
      ],
    );
  }
}
