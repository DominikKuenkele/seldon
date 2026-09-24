import 'package:flutter/material.dart';

import '../models/member.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/sync_service.dart';
import 'sheet_handle.dart';

/// Who a basket or shop is shared with. Every member has full rights: anyone
/// can add people by email or remove anyone, including themselves (leaving).
/// Online-only; the shared entity itself then arrives through normal sync.
class ShareSheet extends StatefulWidget {
  /// `'baskets'` or `'shops'`.
  final String collection;

  /// `'basket'` or `'shop'`, for labels.
  final String noun;
  final String id;
  final String name;

  const ShareSheet({
    required this.collection,
    required this.noun,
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
  String? _currentUserId;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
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
      if (mounted) {
        setState(() {
          _members = members;
          _currentUserId = currentUserId;
        });
      }
    });
  }

  Future<void> _add() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) return;
    final added = await _run(
      () => _apiService.addMember(widget.collection, widget.id, email),
    );
    if (added) {
      _emailController.clear();
      // Pulls the new member count, so the share icon updates.
      SyncService().sync();
      await _load();
    }
  }

  Future<void> _remove(Member member) async {
    final isSelf = member.userId == _currentUserId;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isSelf ? 'Leave ${widget.noun}?' : 'Remove member?'),
        content: Text(
          isSelf
              ? '"${widget.name}" will disappear from your devices. '
                    'If you are the last member, it is deleted.'
              : '${member.email} will lose access to "${widget.name}".',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              isSelf ? 'Leave' : 'Remove',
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
    // Pulls the delete (when leaving) so the list updates right away.
    SyncService().sync();
    if (isSelf) {
      if (mounted) Navigator.of(context).pop();
    } else {
      await _load();
    }
  }

  /// Runs a sharing call, showing its error inline. Returns whether it
  /// succeeded.
  Future<bool> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      return true;
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: SheetHandle()),
            Text(
              'Share "${widget.name}"',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            const Text(
              'Everyone here can edit, share, remove members and delete it.',
              style: TextStyle(color: Colors.grey),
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
                        ? '${member.email} (you)'
                        : member.email,
                  ),
                  trailing: IconButton(
                    icon: Icon(
                      member.userId == _currentUserId
                          ? Icons.logout
                          : Icons.close,
                    ),
                    tooltip: member.userId == _currentUserId
                        ? 'Leave'
                        : 'Remove',
                    onPressed: _busy ? null : () => _remove(member),
                  ),
                ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(_error!, style: TextStyle(color: Colors.red[700])),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      hintText: 'Add by email',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _add(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  icon: const Icon(Icons.person_add_alt_1),
                  tooltip: 'Add',
                  style: IconButton.styleFrom(backgroundColor: Colors.black),
                  onPressed: _busy ? null : _add,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
