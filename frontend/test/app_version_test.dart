import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:seldon/constants/app_version.dart';

void main() {
  test('the version the app reports is the one in pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsLinesSync();
    final version = pubspec
        .firstWhere((line) => line.startsWith('version:'))
        .substring('version:'.length)
        .trim();

    expect(appVersion, version);
  });
}
