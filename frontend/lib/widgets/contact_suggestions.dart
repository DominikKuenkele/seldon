import 'package:material_ui/material_ui.dart';

import '../models/member.dart';

class ContactSuggestions extends StatelessWidget {
  final List<Member> contacts;
  final void Function(String email)? onAdd;

  const ContactSuggestions({
    required this.contacts,
    required this.onAdd,
    super.key,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final contact in contacts)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: OutlinedButton.icon(
            onPressed: onAdd == null ? null : () => onAdd!(contact.email),
            icon: const Icon(Icons.person_add_alt),
            label: Text(contact.email, overflow: TextOverflow.ellipsis),
          ),
        ),
    ],
  );
}

/// Adding by email adds every account with that address, so each address is offered
/// once, until all its accounts are members.
List<Member> suggestedContacts(
  List<Member> contacts,
  List<Member> members,
  String typed,
) {
  final memberIds = {for (final member in members) member.userId};
  final query = typed.trim().toLowerCase();
  final seen = <String>{};
  return [
    for (final contact in contacts)
      if (!memberIds.contains(contact.userId) &&
          contact.email.toLowerCase().contains(query) &&
          seen.add(contact.email.toLowerCase()))
        contact,
  ];
}
