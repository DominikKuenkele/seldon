class ShopGraph {
  final List<GraphNode> nodes;
  final List<GraphEdge> edges;
  final double conflicts;

  ShopGraph({
    required this.nodes,
    required this.edges,
    required this.conflicts,
  });

  factory ShopGraph.fromJson(Map<String, dynamic> json) {
    return ShopGraph(
      nodes: (json['nodes'] as List<dynamic>)
          .map((node) => GraphNode.fromJson(node as Map<String, dynamic>))
          .toList(),
      edges: (json['edges'] as List<dynamic>)
          .map((edge) => GraphEdge.fromJson(edge as Map<String, dynamic>))
          .toList(),
      conflicts: (json['conflicts'] as num?)?.toDouble() ?? 0,
    );
  }
}

class GraphNode {
  final String itemId;
  final String? displayName;
  final int? position;

  GraphNode({required this.itemId, this.displayName, this.position});

  factory GraphNode.fromJson(Map<String, dynamic> json) {
    return GraphNode(
      itemId: json['item_id'].toString(),
      displayName: json['display_name'] as String?,
      position: json['position'] as int?,
    );
  }
}

class GraphEdge {
  final String beforeItemId;
  final String afterItemId;
  final double weight;

  GraphEdge({
    required this.beforeItemId,
    required this.afterItemId,
    required this.weight,
  });

  factory GraphEdge.fromJson(Map<String, dynamic> json) {
    return GraphEdge(
      beforeItemId: json['before_item_id'].toString(),
      afterItemId: json['after_item_id'].toString(),
      weight: (json['weight'] as num?)?.toDouble() ?? 0,
    );
  }
}

class Consumption {
  final int sequence;
  final String itemId;
  final String displayName;
  final String shopId;
  final DateTime consumedAt;

  Consumption({
    required this.sequence,
    required this.itemId,
    required this.displayName,
    required this.shopId,
    required this.consumedAt,
  });

  factory Consumption.fromJson(Map<String, dynamic> json) {
    return Consumption(
      sequence: json['sequence'] as int,
      itemId: json['item_id'].toString(),
      displayName: json['display_name'] as String? ?? '',
      shopId: json['shop_id'].toString(),
      consumedAt: DateTime.fromMillisecondsSinceEpoch(
        json['consumed_at_ms'] as int,
      ),
    );
  }
}

class LocalSyncInfo {
  final int serverCursor;
  final Map<String, int> outboxByState;

  LocalSyncInfo({required this.serverCursor, required this.outboxByState});
}
