import 'auth_service.dart';
import 'debug_service.dart';
import 'locale_service.dart';

Future<void> refreshProfile() async {
  final profile = await AuthService().fetchProfile();
  LocaleService().applyAccountLanguage(profile.language);
  await DebugService().apply(profile.isDebug);
}
