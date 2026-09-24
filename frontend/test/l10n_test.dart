import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shopping/l10n/l10n.dart';
import 'package:shopping/widgets/empty_state.dart';

Widget localizedApp(Locale locale) => MaterialApp(
  locale: locale,
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  localeResolutionCallback: resolveSupportedLocale,
  home: Builder(
    builder: (context) => EmptyState(
      icon: Icons.shopping_cart_outlined,
      text: context.l10n.emptyNothingToBuy,
    ),
  ),
);

void main() {
  testWidgets('shows German when German is chosen', (tester) async {
    await tester.pumpWidget(localizedApp(const Locale('de')));
    await tester.pumpAndSettle();
    expect(find.text('Nichts zu kaufen'), findsOneWidget);
  });

  testWidgets('falls back to English for unsupported languages', (
    tester,
  ) async {
    await tester.pumpWidget(localizedApp(const Locale('fr')));
    await tester.pumpAndSettle();
    expect(find.text('Nothing to buy'), findsOneWidget);
  });

  test('regional variants resolve to their language', () {
    expect(
      resolveSupportedLocale(
        const Locale('de', 'AT'),
        AppLocalizations.supportedLocales,
      ),
      const Locale('de'),
    );
  });

  test('unknown rejection codes get a generic reason', () {
    final en = lookupAppLocalizations(const Locale('en'));
    expect(en.rejectionReason('version_conflict'), en.rejectionVersionConflict);
    expect(en.rejectionReason('something_new'), en.rejectionUnknown);
  });

  test('every language translates every message', () {
    Set<String> keys(String file) =>
        (jsonDecode(File('lib/l10n/$file').readAsStringSync())
                as Map<String, dynamic>)
            .keys
            .where((key) => !key.startsWith('@'))
            .toSet();
    final english = keys('app_en.arb');
    for (final arb
        in Directory('lib/l10n')
            .listSync()
            .map((file) => file.uri.pathSegments.last)
            .where((name) => name.endsWith('.arb'))) {
      expect(keys(arb), english, reason: arb);
    }
  });
}
