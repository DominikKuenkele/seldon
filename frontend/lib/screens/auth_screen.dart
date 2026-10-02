import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../constants/app_constants.dart';
import '../l10n/l10n.dart';
import '../models/auth.dart';
import '../services/auth_service.dart';
import '../services/oidc_login.dart';
import '../widgets/code_field.dart';
import '../widgets/legal_links.dart';
import '../widgets/toast.dart';
import '../widgets/seldon_mark.dart';

enum _Step {
  credentials,
  secondFactor,
  emailCode,
  chooseMethod,
  passwordReset,
  authenticatorSetup,
  recoveryCodes,
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final AuthService _authService = AuthService();
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _codeController = TextEditingController();
  final _secondFactorController = TextEditingController();
  final _newPasswordController = TextEditingController();

  _Step _step = _Step.credentials;
  bool _isLogin = true;
  bool _isLoading = false;
  bool _sessionEnded = false;
  bool _showMoreSignInOptions = false;
  String? _challengeId;
  String? _registrationId;
  String? _resetId;
  AuthenticatorSetup? _setup;
  List<String> _recoveryCodes = [];
  List<OidcProviderInfo> _providers = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sessionEnded = await _authService.needsSignInAgain();
    final email = (await _authService.cachedProfile()).email;
    final providers = await _authService.oidcProviders();
    if (!mounted) return;
    setState(() {
      _sessionEnded = sessionEnded;
      if (sessionEnded && email != null) _emailController.text = email;
      _providers = providers;
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _codeController.dispose();
    _secondFactorController.dispose();
    _newPasswordController.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() => _isLoading = true);
    try {
      await action();
    } on AuthException catch (e) {
      if (!mounted) return;
      if (e.error == AuthError.expired) setState(_restart);
      if (e.error != AuthError.cancelled) {
        showToast(context, context.l10n.authError(e.error));
      }
    } catch (_) {
      if (mounted) showToast(context, context.l10n.errorGeneric);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _restart() {
    _step = _Step.credentials;
    _challengeId = null;
    _registrationId = null;
    _resetId = null;
    _setup = null;
    _codeController.clear();
  }

  void _goTo(_Step step) {
    setState(() {
      _step = step;
      _codeController.clear();
    });
  }

  void _finish() {
    Navigator.of(context)
        .pushNamedAndRemoveUntil('/shopping', (route) => false);
  }

  Future<void> _submitCredentials() async {
    if (!_formKey.currentState!.validate()) return;
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    await _run(() async {
      if (_isLogin) {
        _challengeId = await _authService.login(email, password);
        _goTo(_Step.secondFactor);
      } else {
        _registrationId = await _authService.startRegistration(email);
        _goTo(_Step.emailCode);
      }
    });
  }

  Future<void> _submitSecondFactor() => _run(() async {
    await _authService.confirmLogin(_challengeId!, _codeController.text.trim());
    _finish();
  });

  Future<void> _submitAuthenticatorCode() => _run(() async {
    _recoveryCodes = await _authService.confirmRegistration(
      _setup!.registrationId,
      _codeController.text.trim(),
    );
    _goTo(_Step.recoveryCodes);
  });

  String? get _chosenPassword =>
      _passwordController.text.isEmpty ? null : _passwordController.text;

  Future<void> _submitEmailCode() => _run(() async {
    await _authService.confirmRegistrationEmail(
      _registrationId!,
      _codeController.text.trim(),
      _chosenPassword,
    );
    _goTo(_Step.chooseMethod);
  });

  Future<void> _signUpWithPasskey() => _run(() async {
    _recoveryCodes = await _authService.signUpWithPasskey(_registrationId!);
    _goTo(_Step.recoveryCodes);
  });

  Future<void> _signUpWithAuthenticator() => _run(() async {
    _setup = await _authService.startRegistrationAuthenticator(
      _registrationId!,
    );
    _goTo(_Step.authenticatorSetup);
  });

  Future<void> _startPasswordReset() async {
    final email = _emailController.text.trim();
    if (!email.contains('@')) {
      showToast(context, context.l10n.authInvalidEmail);
      return;
    }
    await _run(() async {
      _resetId = await _authService.startPasswordReset(email);
      _secondFactorController.clear();
      _newPasswordController.clear();
      _goTo(_Step.passwordReset);
    });
  }

  Future<void> _submitPasswordReset() async {
    final newPassword = _newPasswordController.text;
    if (newPassword.isNotEmpty && newPassword.length < minPasswordLength) {
      showToast(context, context.l10n.authPasswordTooShort(minPasswordLength));
      return;
    }
    await _run(() async {
      await _authService.completePasswordReset(
        resetId: _resetId!,
        emailCode: _codeController.text.trim(),
        secondFactor: _secondFactorController.text.trim(),
        newPassword: newPassword.isEmpty ? null : newPassword,
      );
      _finish();
    });
  }

  Future<void> _discardAndContinueAsGuest() async {
    await _authService.discardSignedOutAccount();
    if (mounted) Navigator.of(context).pushReplacementNamed('/');
  }

  Future<void> _signInWithPasskey() => _run(() async {
    await _authService.signInWithPasskey();
    _finish();
  });

  Future<void> _confirmWithPasskey() => _run(() async {
    await _authService.confirmLoginWithPasskey(_challengeId!);
    _finish();
  });

  Future<void> _signInWith(OidcProviderInfo provider) => _run(() async {
    await signInWithOidc(provider, auth: _authService);
    _finish();
  });

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == _Step.credentials && !_sessionEnded,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step != _Step.recoveryCodes) setState(_restart);
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          left: false,
          right: false,
          child: Stack(
            children: [
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ..._buildStep(),
                      if (_step == _Step.credentials) ...[
                        const SizedBox(height: 12),
                        const LegalLinks(),
                      ],
                    ],
                  ),
                ),
              ),
              if (_step == _Step.credentials &&
                  !_sessionEnded &&
                  Navigator.of(context).canPop())
                const Positioned(top: 4, left: 4, child: BackButton()),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildStep() => switch (_step) {
    _Step.credentials => _buildCredentials(),
    _Step.secondFactor => _buildCodeStep(
      title: context.l10n.authSecondFactorTitle,
      hint: context.l10n.authSecondFactorHint,
      onSubmit: _submitSecondFactor,
      acceptsRecoveryCode: true,
      extra: [
        const SizedBox(height: 8),
        TextButton.icon(
          icon: const Icon(Icons.key, color: Colors.black),
          onPressed: _isLoading ? null : _confirmWithPasskey,
          label: Text(context.l10n.authUsePasskey, style: _secondaryStyle),
        ),
      ],
    ),
    _Step.emailCode => _buildCodeStep(
      title: context.l10n.authVerifyEmailTitle,
      hint: context.l10n.authVerifyEmailHint(_emailController.text.trim()),
      onSubmit: _submitEmailCode,
    ),
    _Step.chooseMethod => _buildChooseMethod(),
    _Step.passwordReset => _buildPasswordReset(),
    _Step.authenticatorSetup => _buildAuthenticatorSetup(),
    _Step.recoveryCodes => _buildRecoveryCodes(),
  };

  List<Widget> _buildChooseMethod() {
    final l10n = context.l10n;
    return [
      _title(l10n.authChooseMethodTitle),
      const SizedBox(height: 12),
      Text(
        l10n.authChooseMethodHint,
        style: _secondaryStyle,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 24),
      _primaryButton(l10n.authCreatePasskey, _signUpWithPasskey),
      if (_chosenPassword != null) ...[
        const SizedBox(height: 12),
        _secondaryButton(
          l10n.authUseAuthenticatorApp,
          _isLoading ? null : _signUpWithAuthenticator,
        ),
      ],
    ];
  }

  List<Widget> _buildPasswordReset() {
    final l10n = context.l10n;
    return [
      _title(l10n.authResetTitle),
      const SizedBox(height: 12),
      Text(
        l10n.authResetHint(_emailController.text.trim()),
        style: _secondaryStyle,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 24),
      CodeField(
        controller: _codeController,
        autofocus: true,
        decoration: _inputDecoration(l10n.authEmailCode),
      ),
      const SizedBox(height: 16),
      CodeField(
        controller: _secondFactorController,
        decoration: _inputDecoration(l10n.authSecondFactorCode),
        acceptsRecoveryCode: true,
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _newPasswordController,
        obscureText: true,
        decoration: _inputDecoration(l10n.accountNewPasswordOptional),
        autofillHints: const [AutofillHints.newPassword],
        onSubmitted: (_) => _submitPasswordReset(),
      ),
      const SizedBox(height: 24),
      _primaryButton(l10n.authConfirm, _submitPasswordReset),
    ];
  }

  List<Widget> _buildCredentials() {
    final l10n = context.l10n;
    return [
      const Center(child: SeldonMark(size: 80)),
      const SizedBox(height: 12),
      Text(
        AppConstants.appName,
        style: TextStyle(
          fontSize: 48,
          fontWeight: FontWeight.w600,
          color: Colors.black,
          letterSpacing: -0.5,
        ),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 24),
      if (_sessionEnded) ...[
        Text(
          l10n.authSessionEnded,
          textAlign: TextAlign.center,
          style: _secondaryStyle,
        ),
        const SizedBox(height: 24),
      ],
      if (_isLogin) ...[
        _secondaryButton(
          l10n.authSignInWithPasskey,
          _isLoading ? null : _signInWithPasskey,
        ),
        const SizedBox(height: 12),
        for (final provider in _providers.where((p) => p.listed)) ...[
          _secondaryButton(
            l10n.authSignInWith(provider.displayName),
            _isLoading ? null : () => _signInWith(provider),
          ),
          const SizedBox(height: 12),
        ],
        Text(l10n.authOr, textAlign: TextAlign.center, style: _secondaryStyle),
        const SizedBox(height: 12),
      ],
      Form(
        key: _formKey,
        child: Column(
          children: [
            TextFormField(
              controller: _emailController,
              decoration: _inputDecoration(l10n.authEmail),
              style: TextStyle(fontSize: 16),
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.next,
              validator: (value) {
                if (value == null || value.isEmpty) return l10n.authEnterEmail;
                if (!value.contains('@')) return l10n.authInvalidEmail;
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _passwordController,
              decoration: _inputDecoration(
                _isLogin ? l10n.authPassword : l10n.authPasswordOptional,
              ),
              style: TextStyle(fontSize: 16),
              obscureText: true,
              autofillHints: [
                _isLogin ? AutofillHints.password : AutofillHints.newPassword,
              ],
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submitCredentials(),
              validator: (value) {
                final password = value ?? '';
                if (_isLogin && password.isEmpty) return l10n.authEnterPassword;
                if (!_isLogin &&
                    password.isNotEmpty &&
                    password.length < minPasswordLength) {
                  return l10n.authPasswordTooShort(minPasswordLength);
                }
                return null;
              },
            ),
          ],
        ),
      ),
      if (_isLogin)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: _isLoading ? null : _startPasswordReset,
            child: Text(l10n.authForgotPassword, style: _secondaryStyle),
          ),
        ),
      const SizedBox(height: 16),
      _primaryButton(
        _isLogin ? l10n.authLogin : l10n.authRegister,
        _submitCredentials,
      ),
      const SizedBox(height: 8),
      if (_sessionEnded)
        TextButton(
          onPressed: _isLoading ? null : _discardAndContinueAsGuest,
          child: Text(
            l10n.authDiscardAndContinueAsGuest,
            style: TextStyle(color: Colors.red[700], fontSize: 14),
          ),
        )
      else
        TextButton(
          onPressed: () => setState(() => _isLogin = !_isLogin),
          child: Text(
            _isLogin ? l10n.authSwitchToRegister : l10n.authSwitchToLogin,
            style: _secondaryStyle,
          ),
        ),
      ..._buildMoreSignInOptions(),
    ];
  }

  List<Widget> _buildMoreSignInOptions() {
    final unlisted = _providers.where((p) => !p.listed).toList();
    if (!_isLogin || unlisted.isEmpty) return [];
    if (!_showMoreSignInOptions) {
      return [
        TextButton(
          onPressed: () => setState(() => _showMoreSignInOptions = true),
          child: Text(
            context.l10n.authMoreSignInOptions,
            style: _secondaryStyle,
          ),
        ),
      ];
    }
    return [
      for (final provider in unlisted) ...[
        const SizedBox(height: 12),
        _secondaryButton(
          context.l10n.authSignInWith(provider.displayName),
          _isLoading ? null : () => _signInWith(provider),
        ),
      ],
    ];
  }

  List<Widget> _buildAuthenticatorSetup() {
    final setup = _setup!;
    return _buildCodeStep(
      title: context.l10n.authSetupTitle,
      hint: context.l10n.authSetupHint,
      onSubmit: _submitAuthenticatorCode,
      above: [
        Center(child: QrImageView(data: setup.otpauthUrl, size: 200)),
        const SizedBox(height: 8),
        Text(
          context.l10n.authSetupManual,
          textAlign: TextAlign.center,
          style: _secondaryStyle,
        ),
        SelectableText(
          setup.secret,
          textAlign: TextAlign.center,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  List<Widget> _buildRecoveryCodes() {
    final l10n = context.l10n;
    return [
      _title(l10n.authRecoveryTitle),
      const SizedBox(height: 12),
      Text(l10n.authRecoveryHint, style: _secondaryStyle),
      const SizedBox(height: 16),
      SelectableText(
        _recoveryCodes.join('\n'),
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 16,
          height: 1.6,
        ),
      ),
      const SizedBox(height: 8),
      TextButton.icon(
        icon: const Icon(Icons.copy, size: 18, color: Colors.black),
        label: Text(l10n.authRecoveryCopy, style: _secondaryStyle),
        onPressed: () async {
          await Clipboard.setData(
            ClipboardData(text: _recoveryCodes.join('\n')),
          );
          if (mounted) {
            showToast(context, l10n.authRecoveryCopied);
          }
        },
      ),
      const SizedBox(height: 16),
      _primaryButton(l10n.authRecoverySaved, () async => _finish()),
    ];
  }

  List<Widget> _buildCodeStep({
    required String title,
    required String hint,
    required Future<void> Function() onSubmit,
    bool acceptsRecoveryCode = false,
    List<Widget> above = const [],
    List<Widget> extra = const [],
  }) => [
    _title(title),
    const SizedBox(height: 12),
    Text(hint, style: _secondaryStyle, textAlign: TextAlign.center),
    const SizedBox(height: 24),
    ...above,
    CodeField(
      controller: _codeController,
      autofocus: true,
      decoration: _inputDecoration(context.l10n.authCode),
      style: TextStyle(fontSize: 20, letterSpacing: 4),
      textAlign: TextAlign.center,
      acceptsRecoveryCode: acceptsRecoveryCode,
      onSubmitted: (_) => onSubmit(),
    ),
    const SizedBox(height: 24),
    _primaryButton(context.l10n.authConfirm, onSubmit),
    ...extra,
  ];

  Widget _title(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
  );

  TextStyle get _secondaryStyle =>
      TextStyle(color: Colors.grey[700], fontSize: 14);

  Widget _primaryButton(String label, Future<void> Function() onPressed) =>
      SizedBox(
        height: 56,
        child: ElevatedButton(
          onPressed: _isLoading ? null : onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            elevation: 0,
          ),
          child: _isLoading
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : Text(
                  label,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
        ),
      );

  Widget _secondaryButton(String label, VoidCallback? onPressed) => SizedBox(
    height: 56,
    child: OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.black,
        side: const BorderSide(color: Colors.black, width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Text(label, style: TextStyle(fontSize: 16)),
    ),
  );

  InputDecoration _inputDecoration(String label) => InputDecoration(
    labelText: label,
    labelStyle: TextStyle(color: Colors.grey[700]),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Colors.black, width: 2),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: Colors.grey[300]!, width: 2),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Colors.black, width: 2),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
  );
}
