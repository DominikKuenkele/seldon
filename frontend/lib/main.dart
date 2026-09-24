import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';

import 'constants/app_constants.dart';
import 'constants/app_styles.dart';
import 'l10n/l10n.dart';
import 'screens/auth_screen.dart';
import 'screens/shopping_list_screen.dart';
import 'services/auth_service.dart';
import 'services/locale_service.dart';
import 'services/sync_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  debugPrint('[main] Starting app initialization...');

  await LocaleService().loadCached();
  await SyncService().initialize();

  debugPrint('[main] Sync service initialized, starting app...');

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
      onGenerateTitle: (context) => context.l10n.appTitle,
      locale: LocaleService().locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      localeResolutionCallback: resolveSupportedLocale,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.black,
          primary: Colors.black,
          secondary: Colors.black87,
        ),
        useMaterial3: true,
        textTheme: GoogleFonts.prataTextTheme().copyWith(
          bodyLarge: GoogleFonts.prata(fontSize: 18, color: Colors.black),
          bodyMedium: GoogleFonts.prata(fontSize: 16, color: Colors.black),
          bodySmall: GoogleFonts.prata(fontSize: 14, color: Colors.black),
          labelLarge: GoogleFonts.prata(fontSize: 16, color: Colors.black),
          labelMedium: GoogleFonts.prata(fontSize: 14, color: Colors.black),
          titleLarge: GoogleFonts.prata(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
          titleMedium: GoogleFonts.prata(fontSize: 18, color: Colors.black),
        ),
        scaffoldBackgroundColor: Colors.white,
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
    final isLoggedIn = await _authService.isLoggedIn();
    if (mounted) {
      if (isLoggedIn) {
        Navigator.of(context).pushReplacementNamed('/shopping');
      } else {
        Navigator.of(context).pushReplacementNamed('/auth');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.white,
      body: Center(child: CircularProgressIndicator(color: Colors.black)),
    );
  }
}
