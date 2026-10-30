import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/models/member.dart';
import 'package:seldon/widgets/contact_suggestions.dart';

final contacts = [
  Member(userId: 'a', email: 'anna@example.test'),
  Member(userId: 'b', email: 'ben@example.test'),
];

Future<void> pumpSuggestions(
  WidgetTester tester, {
  void Function(String email)? onAdd,
}) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(
      body: ContactSuggestions(contacts: contacts, onAdd: onAdd),
    ),
  ),
);

void main() {
  testWidgets('every known contact is a button that adds them', (tester) async {
    final added = <String>[];
    await pumpSuggestions(tester, onAdd: added.add);

    expect(find.byType(OutlinedButton), findsNWidgets(2));
    await tester.tap(find.text('ben@example.test'));

    expect(added, ['ben@example.test']);
  });

  testWidgets('while busy the buttons are disabled', (tester) async {
    await pumpSuggestions(tester);

    final buttons = tester.widgetList<OutlinedButton>(
      find.byType(OutlinedButton),
    );
    expect(buttons.every((button) => !button.enabled), isTrue);
  });

  group('suggestedContacts', () {
    final direct = Member(userId: 'direct', email: 'anna@example.test');
    final oidc = Member(userId: 'oidc', email: 'Anna@example.test');
    final ben = Member(userId: 'ben', email: 'ben@example.test');

    List<String> emails(List<Member> contacts) =>
        contacts.map((contact) => contact.email).toList();

    test('offers an address with several accounts once', () {
      expect(emails(suggestedContacts([direct, oidc, ben], [], '')), [
        'anna@example.test',
        'ben@example.test',
      ]);
    });

    test('keeps offering it while one of its accounts is not a member', () {
      expect(emails(suggestedContacts([direct, oidc, ben], [direct], '')), [
        'Anna@example.test',
        'ben@example.test',
      ]);
      expect(
        emails(suggestedContacts([direct, oidc, ben], [direct, oidc], '')),
        ['ben@example.test'],
      );
    });

    test('narrows down to what is typed', () {
      expect(emails(suggestedContacts([direct, ben], [], ' BEN ')), [
        'ben@example.test',
      ]);
    });
  });
}
