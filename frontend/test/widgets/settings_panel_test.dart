import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/l10n/l10n.dart';
import 'package:seldon/models/profile.dart';
import 'package:seldon/services/app_update.dart';
import 'package:seldon/widgets/settings_panel.dart';

void main() {
  testWidgets('the settings tiles paint their ink on the panel', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSettingsPanel(
              context,
              profile: Profile(),
              onAccount: () {},
              onTutorial: () {},
              onWhatsNew: () {},
              onServerChanged: () {},
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(ListTile), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the about dialog links to the source code', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSettingsPanel(
              context,
              profile: Profile(),
              onAccount: () {},
              onTutorial: () {},
              onWhatsNew: () {},
              onServerChanged: () {},
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();

    expect(find.text('Source code'), findsOneWidget);
  });

  testWidgets('an available update is offered at the top of the panel', (
    tester,
  ) async {
    AppUpdateService().value = AppUpdate.recommended;
    addTearDown(() => AppUpdateService().value = AppUpdate.none);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSettingsPanel(
              context,
              profile: Profile(),
              onAccount: () {},
              onTutorial: () {},
              onWhatsNew: () {},
              onServerChanged: () {},
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final tiles = find.byType(ListTile);
    expect(
      find.descendant(of: tiles.first, matching: find.text('Update available')),
      findsOneWidget,
    );
  });

  testWidgets('without an update there is no update tile', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSettingsPanel(
              context,
              profile: Profile(),
              onAccount: () {},
              onTutorial: () {},
              onWhatsNew: () {},
              onServerChanged: () {},
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Update available'), findsNothing);
    expect(find.text('Update needed to sync'), findsNothing);
  });
}
