import 'package:flutter_test/flutter_test.dart';
import 'package:shopping/services/legal_service.dart';

void main() {
  const urls = {
    'de': 'https://example.test/de',
    'en': 'https://example.test/en',
  };

  test('the page in the displayed language comes first', () {
    expect(pickLegalUrl(urls, 'de'), 'https://example.test/de');
  });

  test('other languages fall back to English', () {
    expect(pickLegalUrl(urls, 'fr'), 'https://example.test/en');
  });

  test('the server\'s own pages resolve against its address, others stay', () {
    expect(
      legalPageUri('/legal/imprint', serverUrl: 'https://example.test/api'),
      Uri.parse('https://example.test/api/legal/imprint'),
    );
    expect(
      legalPageUri(
        'https://operator.test/impressum',
        serverUrl: 'https://x.test',
      ),
      Uri.parse('https://operator.test/impressum'),
    );
  });

  test('without English, any page is better than none', () {
    expect(
      pickLegalUrl({'de': 'https://example.test/de'}, 'fr'),
      'https://example.test/de',
    );
    expect(pickLegalUrl({}, 'de'), isNull);
  });
}
