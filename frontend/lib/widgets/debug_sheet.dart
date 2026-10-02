import 'package:material_ui/material_ui.dart';

import '../models/debug_info.dart';
import '../models/shop_metadata.dart';
import '../services/api_service.dart';
import '../services/debug_service.dart';
import '../services/sync_events_service.dart';
import 'sheet_handle.dart';
import '../constants/app_styles.dart';

const _mono = TextStyle(fontFamily: 'monospace', fontSize: 12);

class DebugSheet extends StatefulWidget {
  final String shopId;
  final String basketId;
  final List<ShopMetadata> shops;

  const DebugSheet({
    required this.shopId,
    required this.basketId,
    required this.shops,
    super.key,
  });

  @override
  State<DebugSheet> createState() => _DebugSheetState();
}

class _DebugSheetState extends State<DebugSheet> {
  final ApiService _apiService = ApiService();
  late final Future<LocalSyncInfo> _syncInfo = DebugService().localSyncInfo();
  late final Future<ShopGraph>? _graph = widget.shopId.isEmpty
      ? null
      : _apiService.getShopGraph(widget.shopId);
  late final Future<List<Consumption>>? _consumptions = widget.basketId.isEmpty
      ? null
      : _apiService.getBasketConsumptions(widget.basketId);

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      builder: (context, scrollController) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
          children: [
            const Center(child: SheetHandle()),
            const Text(
              'Debug',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
            _section('Local sync', _buildSyncInfo()),
            _section('Shop graph', _buildGraph()),
            _section('Basket consumptions', _buildConsumptions()),
          ],
        ),
      ),
    );
  }

  Widget _section(String title, Widget child) {
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }

  Widget _buildSyncInfo() {
    return FutureBuilder<LocalSyncInfo>(
      future: _syncInfo,
      builder: (context, snapshot) => _loaded(snapshot, (info) {
        final outbox = info.outboxByState.entries
            .map((e) => '${e.key}=${e.value}')
            .join('  ');
        return Text(
          'cursor ${info.serverCursor}\n'
          'outbox ${outbox.isEmpty ? 'empty' : outbox}\n'
          'live updates ${SyncEventsService().isConnected ? 'connected' : 'disconnected'}',
          style: _mono,
        );
      }),
    );
  }

  Widget _buildGraph() {
    if (_graph == null) return const Text('No shop selected');
    return FutureBuilder<ShopGraph>(
      future: _graph,
      builder: (context, snapshot) => _loaded(snapshot, (graph) {
        if (graph.nodes.isEmpty) return const Text('No consumptions yet');
        final names = {
          for (final node in graph.nodes)
            node.itemId: node.displayName ?? _short(node.itemId),
        };
        String describe(
          Iterable<GraphEdge> edges,
          String Function(GraphEdge) id,
        ) => edges
            .map(
              (e) =>
                  '${names[id(e)] ?? _short(id(e))}×${e.weight.toStringAsFixed(2)}',
            )
            .join(', ');

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'conflicts ${graph.conflicts.toStringAsFixed(2)} · ${graph.nodes.length} items · '
              '${graph.edges.length} pairs',
              style: _mono,
            ),
            const SizedBox(height: 8),
            for (final node in graph.nodes)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${node.position?.toString() ?? '–'}. '
                      '${names[node.itemId]}',
                      style: const TextStyle(fontSize: 15),
                    ),
                    Text(
                      '← ${describe(graph.edges.where((e) => e.afterItemId == node.itemId), (e) => e.beforeItemId)}\n'
                      '→ ${describe(graph.edges.where((e) => e.beforeItemId == node.itemId), (e) => e.afterItemId)}',
                      style: _mono.copyWith(color: AppStyles.textGray),
                    ),
                  ],
                ),
              ),
          ],
        );
      }),
    );
  }

  Widget _buildConsumptions() {
    if (_consumptions == null) return const Text('No basket selected');
    final shopNames = {for (final shop in widget.shops) shop.id: shop.name};
    return FutureBuilder<List<Consumption>>(
      future: _consumptions,
      builder: (context, snapshot) => _loaded(snapshot, (rows) {
        if (rows.isEmpty) return const Text('No consumptions yet');
        return Text(
          rows
              .map(
                (row) =>
                    '#${row.sequence} ${_time(row.consumedAt)} '
                    '${row.displayName} @ '
                    '${shopNames[row.shopId] ?? _short(row.shopId)}',
              )
              .join('\n'),
          style: _mono,
        );
      }),
    );
  }

  Widget _loaded<T>(AsyncSnapshot<T> snapshot, Widget Function(T) builder) {
    if (snapshot.hasError) {
      return Text(
        'Failed to load: ${snapshot.error}',
        style: TextStyle(color: AppStyles.danger),
      );
    }
    if (!snapshot.hasData) {
      return const Padding(
        padding: EdgeInsets.all(8),
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
        ),
      );
    }
    return builder(snapshot.data as T);
  }

  static String _short(String id) => id.length > 8 ? id.substring(0, 8) : id;

  static String _time(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}';
  }
}
