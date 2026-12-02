import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/l10n/l10n.dart';
import 'package:seldon/widgets/selection_sheet.dart';

void main() {
  testWidgets('swiping a row to the left renames it instead of deleting it', (
    tester,
  ) async {
    final renamed = <(String, String)>[];
    var deleteAsked = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SelectionSheet<String>(
            title: 'Baskets',
            emptyText: 'None',
            createLabel: 'Create',
            createHint: 'Name',
            items: const ['Weekly', 'Party'],
            isLoading: false,
            getLabel: (name) => name,
            getId: (name) => name,
            icon: Icons.shopping_basket,
            onSelect: (_) {},
            onDelete: (_) async => deleteAsked = true,
            onRename: (item, name) => renamed.add((item, name)),
            onCreate: (_) {},
          ),
        ),
      ),
    );

    await tester.drag(find.text('Weekly'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    expect(tester.widget<TextField>(field).controller!.text, 'Weekly');

    await tester.enterText(field, 'Groceries');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(renamed, [('Weekly', 'Groceries')]);
    expect(deleteAsked, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(find.text('Weekly'), findsOneWidget, reason: 'the row stays');
  });

  testWidgets('rows with and without buttons are list-row height', (
    tester,
  ) async {
    Future<void> pumpSheet({VoidCallback? onShareTapped}) => tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SelectionSheet<String>(
            title: 'Shops',
            emptyText: 'None',
            createLabel: 'Create',
            createHint: 'Name',
            items: const ['Market', 'Bakery'],
            isLoading: false,
            getLabel: (name) => name,
            getId: (name) => name,
            icon: Icons.store,
            onSelect: (_) {},
            onCreate: (_) {},
            onShare: onShareTapped == null ? null : (_) => onShareTapped(),
          ),
        ),
      ),
    );
    double rowHeight() => tester
        .getSize(
          find
              .ancestor(of: find.text('Market'), matching: find.byType(InkWell))
              .first,
        )
        .height;

    await pumpSheet();
    expect(rowHeight(), SelectionSheet.rowHeight);

    await pumpSheet(onShareTapped: () {});
    expect(rowHeight(), SelectionSheet.rowHeight);
  });

  testWidgets('the create button focuses the name field in the tap itself', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SelectionSheet<String>(
            title: 'Shops',
            emptyText: 'None',
            createLabel: 'Create',
            createHint: 'Name',
            items: const ['Market'],
            isLoading: false,
            getLabel: (name) => name,
            getId: (name) => name,
            icon: Icons.store,
            onSelect: (_) {},
            onCreate: (_) {},
          ),
        ),
      ),
    );
    bool focused() =>
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus;
    expect(focused(), isFalse);

    await tester.tap(find.text('Create'));

    expect(focused(), isTrue);
  });
}
