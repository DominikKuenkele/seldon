import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/l10n/l10n.dart';
import 'package:seldon/services/app_update.dart';
import 'package:seldon/widgets/update_badge.dart';

Future<void> pumpBadge(WidgetTester tester) => tester.pumpWidget(
  MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: const Scaffold(body: UpdateBadge(child: Text('Seldon'))),
  ),
);

void main() {
  tearDown(() => AppUpdateService().value = AppUpdate.none);

  testWidgets('shows nothing extra while the app is current', (tester) async {
    await pumpBadge(tester);

    expect(find.byKey(UpdateBadge.dotKey), findsNothing);
    expect(find.text('Update needed to sync'), findsNothing);
  });

  testWidgets('a recommended update is only a dot', (tester) async {
    await pumpBadge(tester);
    AppUpdateService().value = AppUpdate.recommended;
    await tester.pump();

    final dot = tester.getRect(find.byKey(UpdateBadge.dotKey));
    final title = tester.getRect(find.text('Seldon'));
    expect(
      dot.left,
      greaterThan(title.right),
      reason: 'beside, not on, the text',
    );
    expect(dot.center.dy, lessThan(title.center.dy), reason: 'raised');
    expect(find.text('Update needed to sync'), findsNothing);
  });

  testWidgets('a required update says that syncing stopped', (tester) async {
    await pumpBadge(tester);
    AppUpdateService().value = AppUpdate.required;
    await tester.pump();

    expect(find.text('Seldon'), findsOneWidget);
    expect(find.text('Update needed to sync'), findsOneWidget);
  });
}
