import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:seldon/services/app_update.dart';

http.Response withUpdate(String? hint) => http.Response(
  '',
  hint == 'required' ? 426 : 200,
  headers: {'x-seldon-update': ?hint},
);

void main() {
  test('follows the server\'s latest answer', () {
    final update = AppUpdateService.detached();

    update.observe(withUpdate('recommended'));
    expect(update.value, AppUpdate.recommended);
    update.observe(withUpdate('required'));
    expect(update.value, AppUpdate.required);
    update.observe(withUpdate(null));
    expect(update.value, AppUpdate.none);
    update.observe(withUpdate('something new'));
    expect(update.value, AppUpdate.none);
  });
}
