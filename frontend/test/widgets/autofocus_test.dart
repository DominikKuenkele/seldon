import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/l10n/l10n.dart';
import 'package:seldon/models/profile.dart';
import 'package:seldon/screens/account_screen.dart';
import 'package:seldon/widgets/server_dialog.dart';
import 'package:seldon/widgets/share_sheet.dart';

Widget _app(Widget home) => MaterialApp(
  localizationsDelegates: const [
    AppLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: home,
);

bool _hasFocus(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;

void main() {
  testWidgets('the server dialog focuses its address field', (tester) async {
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => changeServer(context, onSwitched: () {}),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);
    expect(_hasFocus(tester), isTrue);
  });

  testWidgets('the share sheet focuses its email field', (tester) async {
    await tester.pumpWidget(
      _app(
        const Scaffold(
          body: ShareSheet(collection: 'baskets', id: 'home', name: 'Home'),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(TextField), findsOneWidget);
    expect(_hasFocus(tester), isTrue);
  });

  testWidgets('the re-authentication dialog focuses its first field', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (call) async => null,
        );
    await http.runWithClient(() async {
      await tester.pumpWidget(
        _app(
          AccountScreen(
            profile: Profile(kind: AccountKind.direct, email: 'a@b.de'),
            onLoggedOut: () {},
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Change password'));
      await tester.pumpAndSettle();

      final field = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(EditableText),
      );
      expect(field, findsWidgets);
      expect(
        tester.widget<EditableText>(field.first).focusNode.hasFocus,
        isTrue,
      );
    }, () => MockClient(_accountApi));
  });
}

Future<http.Response> _accountApi(http.Request request) async {
  final body = request.url.path.endsWith('/security')
      ? '{"has_password": true, "has_authenticator": false, "passkeys": []}'
      : '[]';
  return http.Response(body, 200);
}
