import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _servedUnderMap = '{map}/map/';
const _mapImageAssets = '../map/assets/';

Iterable<String> _fonts(Object? textFont) sync* {
  if (textFont is List && textFont.every((font) => font is String)) {
    yield* textFont.cast<String>();
  } else if (textFont is List) {
    yield* _literalFonts(textFont);
  }
}

Iterable<String> _literalFonts(List<Object?> expression) sync* {
  if (expression.length == 2 && expression.first == 'literal') {
    yield* (expression[1] as List).cast<String>();
    return;
  }
  for (final part in expression.whereType<List<Object?>>()) {
    yield* _literalFonts(part);
  }
}

String _localPath(String styleUrl) {
  expect(styleUrl, startsWith(_servedUnderMap));
  return _mapImageAssets + styleUrl.substring(_servedUnderMap.length);
}

void main() {
  final styles = Directory('assets/map')
      .listSync()
      .whereType<File>()
      .where((file) => file.path.endsWith('.json'))
      .toList();

  test('there are map styles to check', () => expect(styles, isNotEmpty));

  for (final file in styles) {
    group(file.path, () {
      final style =
          json.decode(file.readAsStringSync()) as Map<String, dynamic>;

      test('every font it uses ships with the map image', () {
        final fonts = {
          for (final layer
              in (style['layers'] as List).cast<Map<String, dynamic>>())
            ..._fonts((layer['layout'] as Map<String, dynamic>?)?['text-font']),
        };
        expect(fonts, isNotEmpty);
        final glyphs = _localPath(style['glyphs'] as String);
        for (final font in fonts) {
          final firstRange = glyphs
              .replaceAll('{fontstack}', font)
              .replaceAll('{range}', '0-255');
          expect(File(firstRange).existsSync(), isTrue, reason: firstRange);
        }
      });

      test('its sprite ships with the map image', () {
        final sprite = _localPath(style['sprite'] as String);
        for (final suffix in ['.json', '.png', '@2x.json', '@2x.png']) {
          expect(
            File('$sprite$suffix').existsSync(),
            isTrue,
            reason: '$sprite$suffix',
          );
        }
      });
    });
  }
}
