import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../services/auth_service.dart';
import '../services/legal_service.dart';
import '../services/server_config.dart';

/// Switching signs out and wipes local data, since the lists belong to the
/// old server.
Future<void> changeServer(
  BuildContext context, {
  required VoidCallback onSwitched,
}) async {
  final url = await showDialog<String>(
    context: context,
    builder: (context) => const _ServerDialog(),
  );
  if (url == null || url == ServerConfig.url || !context.mounted) return;
  final l10n = context.l10n;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(l10n.server),
      content: Text(l10n.serverSwitchWarning),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.serverSwitch),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  await AuthService().logout();
  await ServerConfig.choose(url);
  await LegalService().forget();
  unawaited(LegalService().refresh());
  onSwitched();
}

class _ServerDialog extends StatefulWidget {
  const _ServerDialog();

  @override
  State<_ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<_ServerDialog> {
  final _controller = TextEditingController(text: ServerConfig.url);
  String? _error;
  bool _checking = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    final url = ServerConfig.normalize(_controller.text);
    if (url == null) {
      setState(() => _error = l10n.serverInvalid);
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    final reachable = await ServerConfig.isReachable(url);
    if (!mounted) return;
    if (reachable) {
      Navigator.of(context).pop(url);
    } else {
      setState(() {
        _checking = false;
        _error = l10n.serverUnreachable;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.server),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.serverHint),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(errorText: _error),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => _controller.text = ServerConfig.defaultUrl,
          child: Text(l10n.serverUseDefault),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        TextButton(onPressed: _checking ? null : _submit, child: Text(l10n.ok)),
      ],
    );
  }
}
