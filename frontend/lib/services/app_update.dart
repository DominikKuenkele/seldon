import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

enum AppUpdate { none, recommended, required }

class AppUpdateService extends ValueNotifier<AppUpdate> {
  static final AppUpdateService _instance = AppUpdateService.detached();
  factory AppUpdateService() => _instance;

  AppUpdateService.detached() : super(AppUpdate.none);

  Uri? updateUrl;

  void observe(http.BaseResponse response) {
    final url = Uri.tryParse(response.headers['x-seldon-update-url'] ?? '');
    updateUrl = url != null && url.isScheme('https') ? url : null;
    value = switch (response.headers['x-seldon-update']) {
      'required' => AppUpdate.required,
      'recommended' => AppUpdate.recommended,
      _ => AppUpdate.none,
    };
  }
}
