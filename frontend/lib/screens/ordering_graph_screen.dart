import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';
import '../models/debug_info.dart';
import '../models/ordering_graph.dart';
import '../widgets/debug/arc_diagram.dart';
import '../widgets/debug/precedence_matrix.dart';

enum _View { arcs, matrix }

class OrderingGraphScreen extends StatefulWidget {
  final ShopGraph graph;
  final String shopName;

  const OrderingGraphScreen({
    required this.graph,
    required this.shopName,
    super.key,
  });

  @override
  State<OrderingGraphScreen> createState() => _OrderingGraphScreenState();
}

class _OrderingGraphScreenState extends State<OrderingGraphScreen> {
  late final OrderingGraph _graph = OrderingGraph.from(widget.graph);
  final _transform = TransformationController();
  _View _view = _View.arcs;
  double _threshold = 0;
  bool _conflictsOnly = false;
  int? _selected;
  late List<OrderedPair> _pairs = _visible();
  _View? _fittedView;

  List<OrderedPair> _visible() =>
      _graph.visible(_threshold, conflictsOnly: _conflictsOnly);

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _filter({double? threshold, bool? conflictsOnly}) => setState(() {
    _threshold = threshold ?? _threshold;
    _conflictsOnly = conflictsOnly ?? _conflictsOnly;
    _pairs = _visible();
  });

  void _tap(Offset position) {
    final node = switch (_view) {
      _View.arcs => ArcDiagram.nodeAt(_graph, position),
      _View.matrix => PrecedenceMatrix.nodeAt(_graph, position),
    };
    setState(() => _selected = node == _selected ? null : node);
  }

  void _fitOnce(Size viewport, Size content) {
    if (_fittedView == _view) return;
    _fittedView = _view;
    final scale = _view == _View.matrix
        ? math.min(1.0, viewport.width / content.width)
        : 1.0;
    _transform.value = Matrix4.diagonal3Values(scale, scale, 1);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyles.backgroundWhite,
      appBar: AppBar(
        title: Text('Ordering graph · ${widget.shopName}'),
        backgroundColor: AppStyles.backgroundWhite,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            _buildControls(),
            Expanded(
              child: _graph.length == 0
                  ? const Center(child: Text('No consumptions yet'))
                  : _buildCanvas(),
            ),
            if (_selected case final node?) _buildDetails(node),
          ],
        ),
      ),
    );
  }

  Widget _buildControls() {
    final conflicts = _graph.pairs.where((pair) => pair.isConflict).length;
    final reversed = _graph.pairs.where((pair) => pair.isReversed).length;
    final unavoidable = _graph.pairs
        .where((pair) => pair.ordered)
        .fold(0.0, (sum, pair) => sum + math.min(pair.agreeing, pair.opposing));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${_graph.length} items · ${_graph.pairs.length} pairs · '
            '${_graph.edges} edges · $conflicts conflicting, $reversed reversed · '
            'conflicts ${_graph.conflicts.toStringAsFixed(2)} (server, '
            '≥ ${unavoidable.toStringAsFixed(2)} unavoidable)',
            style: const TextStyle(fontSize: 13, color: AppStyles.textGray),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              SegmentedButton<_View>(
                segments: const [
                  ButtonSegment(value: _View.arcs, label: Text('Arcs')),
                  ButtonSegment(value: _View.matrix, label: Text('Matrix')),
                ],
                selected: {_view},
                showSelectedIcon: false,
                onSelectionChanged: (views) =>
                    setState(() => _view = views.single),
              ),
              const Spacer(),
              const Text('Conflicts only', style: TextStyle(fontSize: 13)),
              Switch(
                value: _conflictsOnly,
                onChanged: (value) => _filter(conflictsOnly: value),
              ),
            ],
          ),
          Row(
            children: [
              Text(
                'Min ${(_threshold * 100).round()} %',
                style: const TextStyle(fontSize: 13),
              ),
              Expanded(
                child: Slider(
                  value: _threshold,
                  onChanged: (value) => _filter(threshold: value),
                ),
              ),
              Text(
                '${_pairs.length} shown',
                style: const TextStyle(fontSize: 13, color: AppStyles.textGray),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCanvas() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.biggest;
        final content = switch (_view) {
          _View.arcs => ArcDiagram.size(_graph, viewport.width),
          _View.matrix => PrecedenceMatrix.size(_graph),
        };
        _fitOnce(viewport, content);
        return ClipRect(
          child: InteractiveViewer(
            transformationController: _transform,
            constrained: false,
            minScale: 0.05,
            maxScale: 6,
            boundaryMargin: const EdgeInsets.all(400),
            child: GestureDetector(
              onTapUp: (details) => _tap(details.localPosition),
              child: CustomPaint(
                size: content,
                painter: switch (_view) {
                  _View.arcs => ArcDiagramPainter(
                    graph: _graph,
                    pairs: _pairs,
                    selected: _selected,
                  ),
                  _View.matrix => PrecedenceMatrixPainter(
                    graph: _graph,
                    pairs: _pairs,
                    selected: _selected,
                  ),
                },
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetails(int node) {
    final relations = _graph.relations(node);
    String list(List<Relation> relations) => relations.isEmpty
        ? '–'
        : relations
              .map(
                (r) =>
                    '${_graph.name(r.node)} ${r.outgoing.toStringAsFixed(1)}'
                    ' / ${r.incoming.toStringAsFixed(1)}',
              )
              .join(', ');
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxHeight: 200),
      decoration: const BoxDecoration(
        color: AppStyles.backgroundWhite,
        border: Border(top: BorderSide(color: AppStyles.lineGray)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_graph.isOrdered(node) ? '${node + 1}. ' : ''}'
              '${_graph.name(node)}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              'Comes before: ${list(relations.after)}\n'
              'Comes after: ${list(relations.before)}\n'
              'Conflicts: ${list(relations.conflicts)}\n'
              'Weights: before / after the other item',
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}
