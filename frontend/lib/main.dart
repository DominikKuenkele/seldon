import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'constants/app_constants.dart';
import 'constants/app_styles.dart';
import 'constants/app_theme.dart';
import 'l10n/l10n.dart';
import 'screens/auth_screen.dart';
import 'screens/shopping_list_screen.dart';
import 'screens/widget_popup.dart';
import 'services/auth_service.dart';
import 'services/database.dart';
import 'services/diagnostics_log.dart';
import 'services/home_widgets.dart';
import 'services/legal_service.dart';
import 'services/locale_service.dart';
import 'services/server_config.dart';
import 'services/sync_events_service.dart';
import 'services/sync_service.dart';
import 'widgets/onboarding.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ServerConfig.load();
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(['Prata'], license);
  });

  await LocaleService().loadCached();
  await LegalService().loadCached();
  await Onboarding.tutorialSeen.load();
  unawaited(LegalService().refresh());
  final diagnostics = DiagnosticsLog()..watchLifecycle();
  await diagnostics.checkOutbox(await DatabaseService().database);
  await SyncService().initialize();
  SyncEventsService().initialize();
  unawaited(registerHomeWidgetCallback());

  runApp(const MainApp());
}

/// `WidgetPopupActivity`'s own engine: the popups over the home screen, without the app.
@pragma('vm:entry-point')
Future<void> widgetPopupMain(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  await ServerConfig.load();
  await LocaleService().loadCached();
  final request = WidgetPopupRequest.parse(
    Uri.tryParse(args.firstOrNull ?? ''),
  );
  if (request == null) return SystemNavigator.pop();
  runApp(WidgetPopupApp(request: request));
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: LocaleService(),
      builder: (context, _) => _buildApp(),
    );
  }

  Widget _buildApp() {
    return MaterialApp(
      title: AppConstants.appName,
      locale: LocaleService().locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      localeResolutionCallback: resolveSupportedLocale,
      theme: appTheme,
      builder: (context, child) {
        if (child == null) return const SizedBox.shrink();
        return ColoredBox(
          color: AppStyles.lightGray,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppConstants.maxContentWidth,
              ),
              child: child,
            ),
          ),
        );
      },
      routes: {
        '/': (context) => const AuthChecker(),
        '/auth': (context) => const AuthScreen(),
        '/shopping': (context) => const ShoppingListScreen(),
      },
      initialRoute: '/',
    );
  }
}

class AuthChecker extends StatefulWidget {
  const AuthChecker({super.key});

  @override
  State<AuthChecker> createState() => _AuthCheckerState();
}

class _AuthCheckerState extends State<AuthChecker> {
  final AuthService _authService = AuthService();

  @override
  void initState() {
    super.initState();
    _checkAuth();
  }

  Future<void> _checkAuth() async {
    if (await _authService.needsSignInAgain()) {
      if (mounted) Navigator.of(context).pushReplacementNamed('/auth');
      return;
    }
    if (mounted) Navigator.of(context).pushReplacementNamed('/shopping');
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.white,
      body: Center(child: CircularProgressIndicator(color: Colors.black)),
    );
  }
}
