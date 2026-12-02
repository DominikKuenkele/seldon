import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../constants/app_styles.dart';
import '../l10n/l10n.dart';
import '../models/auth.dart';
import '../models/profile.dart';
import '../services/auth_service.dart';
import '../widgets/code_field.dart';
import '../widgets/toast.dart';

class AccountScreen extends StatefulWidget {
  final Profile profile;
  final VoidCallback onLoggedOut;

  const AccountScreen({
    required this.profile,
    required this.onLoggedOut,
    super.key,
  });

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final AuthService _authService = AuthService();

  List<DeviceSession>? _sessions;
  AccountSecurity? _security;
  late String? _email = widget.profile.email;
  bool _busy = false;

  bool get _isDirect => widget.profile.kind == AccountKind.direct;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await _run(() async {
      final sessions = await _authService.sessions();
      final security = _isDirect ? await _authService.security() : null;
      if (mounted) {
        setState(() {
          _sessions = sessions;
          _security = security;
        });
      }
    });
  }

  void _showToast(String message) => showToast(context, message);

  Future<bool> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      return true;
    } on AuthException catch (e) {
      if (mounted && e.error != AuthError.cancelled) {
        _showToast(context.l10n.authError(e.error));
      }
      return false;
    } catch (_) {
      if (mounted) _showToast(context.l10n.errorGeneric);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// A passkey if there is one, else (or if that fails) the password with a
  /// code; `null` if cancelled.
  Future<Map<String, dynamic>?> _proveItsYou(String title) async {
    final security = _security;
    if (security != null && security.passkeys.isNotEmpty) {
      try {
        return await _authService.passkeyProof();
      } on AuthException catch (e) {
        if (!security.hasPassword) {
          if (mounted && e.error != AuthError.cancelled) {
            _showToast(context.l10n.authError(e.error));
          }
          return null;
        }
      }
      if (!mounted) return null;
    }
    final l10n = context.l10n;
    final values = await _askFor([
      (l10n.authPassword, _Input.password),
      (l10n.authSecondFactorCode, _Input.secondFactor),
    ], title: title);
    return values == null
        ? null
        : _authService.passwordProof(values[0], values[1]);
  }

  Future<void> _change(
    String title,
    Future<void> Function(Map<String, dynamic> proof) change,
  ) async {
    final proof = await _proveItsYou(title);
    if (proof == null || !mounted) return;
    if (await _run(() => change(proof)) && mounted) {
      _saved();
      await _load();
    }
  }

  void _saved() => _showToast(context.l10n.accountSaved);

  Future<void> _removeUnlessLastWayIn(
    bool allowed,
    String title,
    Future<void> Function(Map<String, dynamic> proof) remove,
  ) async {
    if (!allowed) {
      _showToast(context.l10n.authError(AuthError.lastWayIn));
      return;
    }
    await _change(title, remove);
  }

  Future<void> _setPassword() async {
    final l10n = context.l10n;
    final title = _security!.hasPassword
        ? l10n.accountChangePassword
        : l10n.accountSetPassword;
    final newPassword = await _askFor([
      (l10n.accountNewPassword, _Input.password),
    ], title: title);
    if (newPassword == null || !mounted) return;
    await _change(
      title,
      (proof) => _authService.setPassword(proof, newPassword[0]),
    );
  }

  Future<void> _setUpAuthenticator() async {
    final l10n = context.l10n;
    final proof = await _proveItsYou(l10n.accountSetUpAuthenticator);
    if (proof == null || !mounted) return;
    AuthenticatorSetup? setup;
    final started = await _run(() async {
      setup = await _authService.startAuthenticatorSetup(proof);
    });
    if (!started || !mounted) return;

    final code = await _askFor(
      [(l10n.authCode, _Input.code)],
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
      recoveryCodes = await _authService.confirmAuthenticatorSetup(code[0]);
    });
    if (confirmed && mounted) {
      await _showRecoveryCodes(recoveryCodes);
      await _load();
    }
  }

  Future<void> _changeEmail() async {
    final l10n = context.l10n;
    final title = l10n.accountChangeEmail;
    final newEmail = await _askFor([
      (l10n.accountNewEmail, _Input.email),
    ], title: title);
    if (newEmail == null || !mounted) return;
    final proof = await _proveItsYou(title);
    if (proof == null || !mounted) return;
    String? changeId;
    final started = await _run(() async {
      changeId = await _authService.startEmailChange(proof, newEmail[0]);
    });
    if (!started || !mounted) return;

    final code = await _askFor(
      [(l10n.authCode, _Input.code)],
      title: title,
      above: [Text(l10n.accountEmailCodeSent(newEmail[0].trim()))],
    );
    if (code == null || !mounted) return;
    final confirmed = await _run(
      () => _authService.confirmEmailChange(changeId!, code[0]),
    );
    if (confirmed && mounted) {
      setState(() => _email = newEmail[0].trim().toLowerCase());
      _saved();
      await _load();
    }
  }

  Future<void> _deleteAccount() async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(l10n.accountDelete),
        content: Text(l10n.accountDeleteWarning),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              l10n.accountDelete,
              style: const TextStyle(color: AppStyles.danger),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    Map<String, dynamic>? proof;
    if (_isDirect) {
      proof = await _proveItsYou(l10n.accountDelete);
      if (proof == null || !mounted) return;
    }
    final deleted = await _run(() => _authService.deleteAccount(proof));
    if (!deleted || !mounted) return;
    Navigator.of(context).pop();
    widget.onLoggedOut();
  }

  Future<void> _showRecoveryCodes(List<String> codes) => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      scrollable: true,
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

  /// One field per (label, input) pair; `null` if cancelled.
  Future<List<String>?> _askFor(
    List<(String, _Input)> fields, {
    required String title,
    List<Widget> above = const [],
  }) => showDialog<List<String>>(
    context: context,
    builder: (context) =>
        _AskForDialog(title: title, fields: fields, above: above),
  );

  Future<void> _logout() async {
    setState(() => _busy = true);
    await _authService.logout();
    if (!mounted) return;
    Navigator.of(context).pop();
    widget.onLoggedOut();
  }

  Future<void> _signOut(DeviceSession session) async {
    final revoked = await _run(() => _authService.revokeSession(session.id));
    if (revoked) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: AppStyles.backgroundWhite,
      appBar: AppBar(
        title: Text(l10n.account),
        backgroundColor: AppStyles.backgroundWhite,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(top: false, child: _buildContent(l10n)),
    );
  }

  Widget _buildContent(AppLocalizations l10n) {
    return SingleChildScrollView(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_email ?? '', textAlign: TextAlign.center),
          if (_security != null) ..._buildSecurity(_security!),
          _sectionTitle(l10n.accountDevices),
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
                          style: const TextStyle(color: AppStyles.danger),
                        ),
                      ),
              ),
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Icons.delete_forever, color: AppStyles.danger),
            title: Text(
              l10n.accountDelete,
              style: const TextStyle(color: AppStyles.danger),
            ),
            onTap: _busy ? null : _deleteAccount,
          ),
          ListTile(
            leading: const Icon(Icons.logout, color: AppStyles.danger),
            title: Text(
              l10n.logout,
              style: const TextStyle(color: AppStyles.danger),
            ),
            onTap: _busy ? null : _logout,
          ),
        ],
      ),
    );
  }

  List<Widget> _buildSecurity(AccountSecurity security) {
    final l10n = context.l10n;
    return [
      _sectionTitle(l10n.authEmail),
      ListTile(
        leading: const Icon(Icons.alternate_email),
        title: Text(l10n.accountChangeEmail),
        onTap: _busy ? null : _changeEmail,
      ),
      _sectionTitle(l10n.authPassword),
      ListTile(
        leading: const Icon(Icons.password),
        title: Text(
          security.hasPassword
              ? l10n.accountChangePassword
              : l10n.accountSetPassword,
        ),
        onTap: _busy ? null : _setPassword,
      ),
      if (security.hasPassword)
        ListTile(
          leading: const Icon(Icons.remove_circle_outline),
          title: Text(l10n.accountRemovePassword),
          onTap: _busy
              ? null
              : () => _removeUnlessLastWayIn(
                  security.canRemovePassword,
                  l10n.accountRemovePassword,
                  _authService.removePassword,
                ),
        ),
      _sectionTitle(l10n.authUseAuthenticatorApp),
      ListTile(
        leading: const Icon(Icons.phonelink_lock),
        title: Text(
          security.hasAuthenticator
              ? l10n.accountReplaceAuthenticator
              : l10n.accountSetUpAuthenticator,
        ),
        onTap: _busy ? null : _setUpAuthenticator,
      ),
      if (security.hasAuthenticator)
        ListTile(
          leading: const Icon(Icons.remove_circle_outline),
          title: Text(l10n.accountRemoveAuthenticator),
          onTap: _busy
              ? null
              : () => _removeUnlessLastWayIn(
                  security.canRemoveAuthenticator,
                  l10n.accountRemoveAuthenticator,
                  _authService.removeAuthenticator,
                ),
        ),
      _sectionTitle(l10n.accountPasskeys),
      for (final passkey in security.passkeys)
        ListTile(
          leading: const Icon(Icons.key),
          title: Text(passkey.name),
          subtitle: Text(
            passkey.lastUsedAt == null
                ? l10n.accountPasskeyNeverUsed
                : l10n.accountLastUsed(
                    MaterialLocalizations.of(context)
                        .formatMediumDate(passkey.lastUsedAt!),
                  ),
          ),
          trailing: IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: l10n.remove,
            onPressed: _busy
                ? null
                : () => _removeUnlessLastWayIn(
                    security.canRemovePasskey,
                    l10n.remove,
                    (proof) => _authService.deletePasskey(passkey.id, proof),
                  ),
          ),
        ),
      ListTile(
        leading: const Icon(Icons.add),
        title: Text(l10n.accountAddPasskey),
        onTap: _busy
            ? null
            : () => _change(
                l10n.accountAddPasskey,
                (proof) =>
                    _authService.addPasskey(proof, AuthService.deviceName()),
              ),
      ),
    ];
  }

  Widget _sectionTitle(String title) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
  );
}

enum _Input { email, password, code, secondFactor }

class _AskForDialog extends StatefulWidget {
  final String title;
  final List<(String, _Input)> fields;
  final List<Widget> above;

  const _AskForDialog({
    required this.title,
    required this.fields,
    required this.above,
  });

  @override
  State<_AskForDialog> createState() => _AskForDialogState();
}

// Owns the controllers so they outlive the dialog's closing animation.
class _AskForDialogState extends State<_AskForDialog> {
  late final _controllers = [
    for (final _ in widget.fields) TextEditingController(),
  ];

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fields = widget.fields;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ...widget.above,
          for (var i = 0; i < fields.length; i++)
            if (fields[i].$2 == _Input.password)
              TextField(
                controller: _controllers[i],
                autofocus: i == 0,
                obscureText: true,
                decoration: InputDecoration(labelText: fields[i].$1),
              )
            else if (fields[i].$2 == _Input.email)
              TextField(
                controller: _controllers[i],
                autofocus: i == 0,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: InputDecoration(labelText: fields[i].$1),
              )
            else
              CodeField(
                controller: _controllers[i],
                autofocus: i == 0,
                decoration: InputDecoration(labelText: fields[i].$1),
                acceptsRecoveryCode: fields[i].$2 == _Input.secondFactor,
              ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context)
              .pop([for (final controller in _controllers) controller.text]),
          child: Text(context.l10n.authConfirm),
        ),
      ],
    );
  }
}
