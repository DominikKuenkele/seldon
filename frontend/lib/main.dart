import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'constants/app_constants.dart';
import 'constants/app_styles.dart';
import 'l10n/l10n.dart';
import 'screens/auth_screen.dart';
import 'screens/shopping_list_screen.dart';
import 'services/auth_service.dart';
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
  await SyncService().initialize();
  SyncEventsService().initialize();

  runApp(const MainApp());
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
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.black,
          dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
          primary: Colors.black,
          secondary: Colors.black87,
          surface: Colors.white,
        ),
        useMaterial3: true,
        fontFamily: AppStyles.fontFamily,
        textTheme: const TextTheme(
          bodyLarge: TextStyle(fontSize: 18, color: Colors.black),
          bodyMedium: TextStyle(fontSize: 16, color: Colors.black),
          bodySmall: TextStyle(fontSize: 14, color: Colors.black),
          labelLarge: TextStyle(fontSize: 16, color: Colors.black),
          labelMedium: TextStyle(fontSize: 14, color: Colors.black),
          titleLarge: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
          titleMedium: TextStyle(fontSize: 18, color: Colors.black),
        ),
        scaffoldBackgroundColor: Colors.white,
        inputDecorationTheme: AppStyles.inputDecorationTheme,
        dialogTheme: const DialogThemeData(backgroundColor: Colors.white),
        filledButtonTheme: AppStyles.filledButtonTheme,
        outlinedButtonTheme: AppStyles.outlinedButtonTheme,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0,
        ),
      ),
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
    await _authService.ensureSession();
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
