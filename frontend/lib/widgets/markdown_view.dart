import 'package:flutter/gestures.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Renders the small Markdown subset of the backend's legal texts (headings,
/// paragraphs, lists, emphasis, links, line breaks) in the app's own styles.
class MarkdownView extends StatefulWidget {
  final String markdown;

  const MarkdownView(this.markdown, {super.key});

  @override
  State<MarkdownView> createState() => _MarkdownViewState();
}

class _MarkdownViewState extends State<MarkdownView> {
  final List<TapGestureRecognizer> _recognizers = [];
  late List<md.Node> _nodes = _parse(widget.markdown);

  @override
  void didUpdateWidget(MarkdownView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.markdown != widget.markdown) _nodes = _parse(widget.markdown);
  }

  static List<md.Node> _parse(String markdown) => md.Document(
    extensionSet: md.ExtensionSet.commonMark,
    encodeHtml: false,
  ).parse(markdown);

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final node in _nodes) ..._block(context, node)],
    );
  }

  List<Widget> _block(BuildContext context, md.Node node) {
    final text = Theme.of(context).textTheme;
    if (node is! md.Element) {
      return [
        _paragraph(context, [node], text.bodyMedium),
      ];
    }
    return switch (node.tag) {
      'h1' => [
        _spaced(_paragraph(context, node.children, text.headlineSmall), 16),
      ],
      'h2' => [
        _spaced(_paragraph(context, node.children, text.titleLarge), 12),
      ],
      'h3' => [
        _spaced(_paragraph(context, node.children, text.titleMedium), 8),
      ],
      'ul' || 'ol' => [
        for (final (index, item)
            in (node.children ?? const <md.Node>[]).indexed)
          Padding(
            padding: const EdgeInsets.only(left: 8, bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 24,
                  child: Text(
                    node.tag == 'ol' ? '${index + 1}.' : '•',
                    style: text.bodyMedium,
                  ),
                ),
                Expanded(
                  child: _paragraph(
                    context,
                    _listItemContent(item),
                    text.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
      ],
      _ => [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _paragraph(context, node.children, text.bodyMedium),
        ),
      ],
    };
  }

  List<md.Node>? _listItemContent(md.Node item) {
    final children = item is md.Element
        ? item.children ?? const <md.Node>[]
        : [item];
    return [
      for (final child in children)
        if (child is md.Element && child.tag == 'p')
          ...?child.children
        else
          child,
    ];
  }

  Widget _spaced(Widget child, double top) => Padding(
    padding: EdgeInsets.only(top: top, bottom: 8),
    child: child,
  );

  Widget _paragraph(
    BuildContext context,
    List<md.Node>? children,
    TextStyle? style,
  ) => Text.rich(
    TextSpan(
      style: style,
      children: [
        for (final child in children ?? const <md.Node>[])
          _inline(context, child),
      ],
    ),
  );

  InlineSpan _inline(BuildContext context, md.Node node) {
    if (node is md.Text) return TextSpan(text: node.text);
    if (node is! md.Element) return TextSpan(text: node.textContent);
    final children = [
      for (final child in node.children ?? const <md.Node>[])
        _inline(context, child),
    ];
    return switch (node.tag) {
      'br' => const TextSpan(text: '\n'),
      'strong' => TextSpan(
        style: const TextStyle(fontWeight: FontWeight.bold),
        children: children,
      ),
      'em' => TextSpan(
        style: const TextStyle(fontStyle: FontStyle.italic),
        children: children,
      ),
      'a' => _link(context, node, children),
      _ => TextSpan(children: children),
    };
  }

  InlineSpan _link(
    BuildContext context,
    md.Element node,
    List<InlineSpan> children,
  ) {
    final href = node.attributes['href'];
    if (href == null) return TextSpan(children: children);
    final recognizer = TapGestureRecognizer()
      ..onTap = () => launchUrl(Uri.parse(href));
    _recognizers.add(recognizer);
    return TextSpan(
      style: TextStyle(
        color: Theme.of(context).colorScheme.primary,
        decoration: TextDecoration.underline,
      ),
      recognizer: recognizer,
      children: children,
    );
  }
}
