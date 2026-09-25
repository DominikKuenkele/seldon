import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../constants/app_styles.dart';
import '../l10n/l10n.dart';
import '../models/auth.dart';
import '../models/profile.dart';
import '../services/auth_service.dart';
import 'sheet_handle.dart';

class AccountSheet extends StatefulWidget {
  final Profile profile;
  final VoidCallback onLoggedOut;

  const AccountSheet({
    required this.profile,
    required this.onLoggedOut,
    super.key,
  });

  @override
  State<AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends State<AccountSheet> {
  final AuthService _authService = AuthService();
  final _emailCodeController = TextEditingController();

  List<DeviceSession>? _sessions;
  late bool _emailVerified = widget.profile.emailVerified;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  @override
  void dispose() {
    _emailCodeController.dispose();
    super.dispose();
  }

  Future<void> _loadSessions() async {
    await _run(() async {
      final sessions = await _authService.sessions();
      if (mounted) setState(() => _sessions = sessions);
    });
  }

  Future<bool> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      return true;
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = context.l10n.authError(e.error));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _saved() {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.l10n.accountSaved)));
  }

  Future<void> _verifyEmail() async {
    final verified = await _run(
      () => _authService.verifyEmail(_emailCodeController.text.trim()),
    );
    if (verified && mounted) setState(() => _emailVerified = true);
  }

  Future<void> _changePassword() async {
    final l10n = context.l10n;
    final values = await _askFor([
      (l10n.accountCurrentPassword, true),
      (l10n.authCode, false),
      (l10n.accountNewPassword, true),
    ], title: l10n.accountChangePassword);
    if (values == null) return;
    final changed = await _run(
      () => _authService.changePassword(
        currentPassword: values[0],
        code: values[1],
        newPassword: values[2],
      ),
    );
    if (changed && mounted) {
      _saved();
      _loadSessions();
    }
  }

  Future<void> _replaceAuthenticator() async {
    final l10n = context.l10n;
    final values = await _askFor([
      (l10n.authPassword, true),
      (l10n.authCode, false),
    ], title: l10n.accountReplaceAuthenticator);
    if (values == null) return;
    AuthenticatorSetup? setup;
    final started = await _run(() async {
      setup = await _authService.startAuthenticatorReplacement(
        values[0],
        values[1],
      );
    });
    if (!started || !mounted) return;

    final code = await _askFor(
      [(l10n.authCode, false)],
      title: l10n.authSetupTitle,
      above: [
        Text(l10n.authSetupHint),
        const SizedBox(height: 12),
        Center(child: QrImageView(data: setup!.otpauthUrl, size: 180)),
        SelectableText(
          setup!.secret,
          textAlign: TextAlign.center,
          style: const TextStyle(fontFamily: 'monospace'),
        ),
      ],
    );
    if (code == null) return;
    List<String> recoveryCodes = [];
    final confirmed = await _run(() async {
      recoveryCodes = await _authService.confirmAuthenticatorReplacement(
        code[0],
      );
    });
    if (confirmed && mounted) {
      await _showRecoveryCodes(recoveryCodes);
      _loadSessions();
    }
  }

  Future<void> _showRecoveryCodes(List<String> codes) => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      title: Text(context.l10n.authRecoveryTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(context.l10n.authRecoveryHint),
          const SizedBox(height: 12),
          SelectableText(
            codes.join('\n'),
            style: const TextStyle(fontFamily: 'monospace', height: 1.6),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () =>
              Clipboard.setData(ClipboardData(text: codes.join('\n'))),
          child: Text(context.l10n.authRecoveryCopy),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.authRecoverySaved),
        ),
      ],
    ),
  );

  /// One text field per (label, obscured) pair; `null` if cancelled.
  Future<List<String>?> _askFor(
    List<(String, bool)> fields, {
    required String title,
    List<Widget> above = const [],
  }) async {
    final controllers = [for (final _ in fields) TextEditingController()];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ...above,
              for (var i = 0; i < fields.length; i++)
                TextField(
                  controller: controllers[i],
                  obscureText: fields[i].$2,
                  decoration: InputDecoration(labelText: fields[i].$1),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.l10n.authConfirm),
          ),
        ],
      ),
    );
    final values = [for (final c in controllers) c.text];
    for (final controller in controllers) {
      controller.dispose();
    }
    return confirmed == true ? values : null;
  }

  Future<void> _logout() async {
    setState(() => _busy = true);
    await _authService.logout();
    if (!mounted) return;
    Navigator.of(context).pop();
    widget.onLoggedOut();
  }

  Future<void> _signOut(DeviceSession session) async {
    final revoked = await _run(() => _authService.revokeSession(session.id));
    if (revoked) _loadSessions();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final profile = widget.profile;
    final isDirect = profile.kind == AccountKind.direct;
    return Container(
      decoration: const BoxDecoration(
        color: AppStyles.backgroundWhite,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppStyles.sheetRadius),
        ),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: SheetHandle()),
            Text(
              l10n.account,
              style: AppStyles.sheetTitleStyle,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(profile.email ?? '', textAlign: TextAlign.center),
            if (isDirect && !_emailVerified) _buildEmailVerification(),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_error!, style: const TextStyle(color: Colors.red)),
              ),
            if (isDirect) ...[
              ListTile(
                leading: const Icon(Icons.password),
                title: Text(l10n.accountChangePassword),
                onTap: _busy ? null : _changePassword,
              ),
              ListTile(
                leading: const Icon(Icons.phonelink_lock),
                title: Text(l10n.accountReplaceAuthenticator),
                onTap: _busy ? null : _replaceAuthenticator,
              ),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                l10n.accountDevices,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            if (_sessions == null)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              for (final session in _sessions!)
                ListTile(
                  leading: const Icon(Icons.devices),
                  title: Text(session.deviceName),
                  subtitle: Text(
                    session.current
                        ? l10n.accountThisDevice
                        : l10n.accountLastUsed(
                            MaterialLocalizations.of(context)
                                .formatMediumDate(session.lastUsedAt),
                          ),
                  ),
                  trailing: session.current
                      ? null
                      : TextButton(
                          onPressed: _busy ? null : () => _signOut(session),
                          child: Text(
                            l10n.accountSignOutDevice,
                            style: const TextStyle(color: Colors.red),
                          ),
                        ),
                ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.logout, color: Colors.red),
              title: Text(
                l10n.logout,
                style: const TextStyle(color: Colors.red),
              ),
              onTap: _busy ? null : _logout,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmailVerification() {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.accountEmailUnconfirmed,
            style: const TextStyle(color: Colors.orange),
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _emailCodeController,
                  decoration: InputDecoration(
                    hintText: l10n.authCode,
                    border: const OutlineInputBorder(),
                  ),
                  autofillHints: const [AutofillHints.oneTimeCode],
                ),
              ),
              TextButton(
                onPressed: _busy ? null : _verifyEmail,
                child: Text(l10n.authConfirm),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _busy
                  ? null
                  : () => _run(_authService.resendEmailVerification),
              child: Text(l10n.authResendCode),
            ),
          ),
        ],
      ),
    );
  }
}
