import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/member.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/sync_service.dart';
import 'sheet_handle.dart';

class ShareSheet extends StatefulWidget {
  /// `'baskets'` or `'shops'`.
  final String collection;

  final String id;
  final String name;

  const ShareSheet({
    required this.collection,
    required this.id,
    required this.name,
    super.key,
  });

  @override
  State<ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<ShareSheet> {
  final ApiService _apiService = ApiService();
  final TextEditingController _emailController = TextEditingController();

  List<Member>? _members;
  List<Member> _contacts = [];
  String? _currentUserId;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _emailController.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final currentUserId = await AuthService().currentUserId();
    await _run(() async {
      final members = await _apiService.listMembers(
        widget.collection,
        widget.id,
      );
      final contacts = await _apiService.contacts();
      if (mounted) {
        setState(() {
          _members = members;
          _contacts = contacts;
          _currentUserId = currentUserId;
        });
      }
    });
  }

  List<Member> get _suggestions {
    final memberIds = {
      for (final member in _members ?? <Member>[]) member.userId,
    };
    final typed = _emailController.text.trim().toLowerCase();
    return _contacts
        .where((contact) => !memberIds.contains(contact.userId))
        .where((contact) => contact.email.toLowerCase().contains(typed))
        .toList();
  }

  Future<void> _add([String? chosenEmail]) async {
    final email = chosenEmail ?? _emailController.text.trim();
    if (email.isEmpty) return;
    final added = await _run(
      () => _apiService.addMember(widget.collection, widget.id, email),
    );
    if (added) {
      _emailController.clear();
      // Pulls the new member count for the share icon.
      unawaited(SyncService().sync());
      await _load();
    }
  }

  Future<void> _remove(Member member) async {
    final l10n = context.l10n;
    final isSelf = member.userId == _currentUserId;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(
          !isSelf
              ? l10n.removeMemberTitle
              : widget.collection == 'baskets'
              ? l10n.leaveBasketTitle
              : l10n.leaveShopTitle,
        ),
        content: Text(
          isSelf
              ? l10n.leaveMessage(widget.name)
              : l10n.removeMemberMessage(member.email, widget.name),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              l10n.cancel,
              style: const TextStyle(color: Colors.grey),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              isSelf ? l10n.leave : l10n.remove,
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final removed = await _run(
      () =>
          _apiService.removeMember(widget.collection, widget.id, member.userId),
    );
    if (!removed) return;
    // Pulls the delete when leaving.
    unawaited(SyncService().sync());
    if (isSelf) {
      if (mounted) Navigator.of(context).pop();
    } else {
      await _load();
    }
  }

  Future<bool> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      return true;
    } on SharingException catch (e) {
      if (mounted) setState(() => _error = context.l10n.sharingError(e.error));
      return false;
    } catch (_) {
      if (mounted) setState(() => _error = context.l10n.errorGeneric);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final members = _members;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.of(context).viewPadding.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: SheetHandle()),
              Text(
                l10n.shareTitle(widget.name),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.shareExplanation,
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 16),
              if (members == null && _busy)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: CircularProgressIndicator(color: Colors.black),
                  ),
                ),
              if (members != null)
                for (final member in members)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.person_outline),
                    title: Text(
                      member.userId == _currentUserId
                          ? l10n.memberYou(member.email)
                          : member.email,
                    ),
                    trailing: IconButton(
                      icon: Icon(
                        member.userId == _currentUserId
                            ? Icons.logout
                            : Icons.close,
                      ),
                      tooltip: member.userId == _currentUserId
                          ? l10n.leave
                          : l10n.remove,
                      onPressed: _busy ? null : () => _remove(member),
                    ),
                  ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    _error!,
                    style: TextStyle(color: Colors.red[700]),
                  ),
                ),
              if (_suggestions.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final contact in _suggestions)
                      ActionChip(
                        avatar: const Icon(Icons.person_add_alt, size: 18),
                        label: Text(contact.email),
                        onPressed: _busy ? null : () => _add(contact.email),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        hintText: l10n.addByEmailHint,
                        border: const OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => _add(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    icon: const Icon(Icons.person_add_alt_1),
                    tooltip: l10n.add,
                    style: IconButton.styleFrom(backgroundColor: Colors.black),
                    onPressed: _busy ? null : _add,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
