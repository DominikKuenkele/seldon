import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/widgets/amount_pill.dart';

void main() {
  testWidgets('the input marks only the amount', (tester) async {
    final controller = AmountHighlightingController()..text = 'oat #2 milk';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TextField(controller: controller)),
      ),
    );

    final span = controller.buildTextSpan(
      context: tester.element(find.byType(TextField)),
      withComposing: false,
    );
    final marked = span.children!
        .cast<TextSpan>()
        .where((child) => child.style?.backgroundColor != null)
        .map((child) => child.text);
    expect(marked, ['#2']);
    expect(span.toPlainText(), 'oat #2 milk');
  });
}
