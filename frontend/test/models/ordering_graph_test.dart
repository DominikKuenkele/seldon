import 'package:flutter_test/flutter_test.dart';
import 'package:seldon/models/debug_info.dart';
import 'package:seldon/models/ordering_graph.dart';

ShopGraph graph(
  List<String> ordered, {
  List<String> unordered = const [],
  required Map<(String, String), double> weights,
}) => ShopGraph(
  nodes: [
    for (var i = 0; i < ordered.length; i++)
      GraphNode(itemId: ordered[i], displayName: ordered[i], position: i),
    for (final id in unordered) GraphNode(itemId: id, displayName: id),
  ],
  edges: [
    for (final MapEntry(key: (before, after), :value) in weights.entries)
      GraphEdge(beforeItemId: before, afterItemId: after, weight: value),
  ],
  conflicts: 0,
);

void main() {
  test('keeps both directions in one pair per item pair', () {
    final ordering = OrderingGraph.from(
      graph(
        ['bread', 'milk'],
        weights: {('bread', 'milk'): 3, ('milk', 'bread'): 1},
      ),
    );

    expect(ordering.pairs, hasLength(1));
    expect(ordering.pairs.single.earlier, 0);
    expect(ordering.pairs.single.later, 1);
    expect(ordering.pairs.single.agreeing, 3);
    expect(ordering.pairs.single.opposing, 1);
    expect(ordering.pairs.single.isConflict, isTrue);
    expect(ordering.pairs.single.isReversed, isFalse);
  });

  test('a pair the order puts against the majority is reversed', () {
    final ordering = OrderingGraph.from(
      graph(
        ['bread', 'milk', 'beer'],
        weights: {
          ('bread', 'milk'): 2,
          ('beer', 'bread'): 4,
          ('bread', 'beer'): 1,
        },
      ),
    );
    final reversed = ordering.pairs.where((pair) => pair.isReversed);

    expect(reversed, hasLength(1));
    expect((reversed.single.earlier, reversed.single.later), (0, 2));
    expect(reversed.single.strength, 4);
  });

  test('pairs that cancel out are kept as conflicts', () {
    final ordering = OrderingGraph.from(
      graph(['a', 'b'], weights: {('a', 'b'): 2, ('b', 'a'): 2}),
    );

    expect(ordering.pairs.single.isConflict, isTrue);
    expect(ordering.pairs.single.isReversed, isFalse);
  });

  test('opposing weights add up to the server conflicts', () {
    final ordering = OrderingGraph.from(
      graph(
        ['a', 'b', 'c'],
        unordered: ['new'],
        weights: {
          ('a', 'b'): 3,
          ('b', 'a'): 1.5,
          ('c', 'a'): 2,
          ('b', 'c'): 1,
          ('new', 'a'): 5,
        },
      ),
    );
    final opposing = ordering.pairs
        .where((pair) => pair.isConflict)
        .fold(0.0, (sum, pair) => sum + pair.opposing);

    expect(opposing, 3.5);
    expect(ordering.edges, 5);
  });

  test('the threshold keeps the strong pairs, weakest first', () {
    final ordering = OrderingGraph.from(
      graph(
        ['a', 'b', 'c'],
        weights: {('a', 'b'): 1, ('a', 'c'): 4, ('c', 'b'): 2},
      ),
    );

    expect(ordering.visible(0.5).map((pair) => pair.strength).toList(), [2, 4]);
    expect(ordering.visible(0, conflictsOnly: true).map((pair) => pair.later), [
      2,
    ]);
  });

  test('relations list the strongest neighbours on each side', () {
    final ordering = OrderingGraph.from(
      graph(
        ['a', 'b', 'c', 'd'],
        weights: {('a', 'b'): 1, ('c', 'b'): 3, ('b', 'd'): 2},
      ),
    );
    final relations = ordering.relations(1);

    expect(relations.before.map((r) => ordering.name(r.node)), ['c', 'a']);
    expect(relations.after.map((r) => ordering.name(r.node)), ['d']);
    expect(relations.conflicts.map((r) => ordering.name(r.node)), ['c']);
  });

  test('unordered nodes come last and know they are unordered', () {
    final ordering = OrderingGraph.from(
      graph(['a'], unordered: ['new'], weights: {}),
    );

    expect(ordering.name(1), 'new');
    expect(ordering.isOrdered(0), isTrue);
    expect(ordering.isOrdered(1), isFalse);
  });
}
