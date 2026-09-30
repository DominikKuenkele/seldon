import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shopping/widgets/markdown_view.dart';

void main() {
  testWidgets('renders the legal texts\' Markdown as plain app text', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MarkdownView(
            '# Impressum\n\n'
            'Erika \\<b\\>Mustermann  \nMusterstraße 1\n\n'
            '- Sessions: 90 days\n'
            '- Mail: [erika@example.test](mailto:erika@example.test)\n',
          ),
        ),
      ),
    );

    expect(find.text('Impressum'), findsOneWidget);
    expect(find.text('Erika <b>Mustermann\nMusterstraße 1'), findsOneWidget);
    expect(find.text('Sessions: 90 days'), findsOneWidget);
    expect(find.text('Mail: erika@example.test'), findsOneWidget);
    expect(find.text('•'), findsNWidgets(2));
  });
}
