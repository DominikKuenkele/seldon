import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// RFC 6238 with the server's parameters (SHA-1, 6 digits, 30s steps).
String totpCode(String base32Secret, {int stepsAhead = 0}) {
  final counter =
      DateTime.now().millisecondsSinceEpoch ~/ 1000 ~/ 30 + stepsAhead;
  final message = ByteData(8)..setUint64(0, counter);
  final digest = Hmac(
    sha1,
    _base32Decode(base32Secret),
  ).convert(message.buffer.asUint8List()).bytes;
  final offset = digest.last & 0x0f;
  final binary =
      (digest[offset] & 0x7f) << 24 |
      digest[offset + 1] << 16 |
      digest[offset + 2] << 8 |
      digest[offset + 3];
  return (binary % 1000000).toString().padLeft(6, '0');
}

List<int> _base32Decode(String input) {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  final bytes = <int>[];
  var buffer = 0;
  var bits = 0;
  for (final char in input.toUpperCase().replaceAll('=', '').split('')) {
    buffer = buffer << 5 | alphabet.indexOf(char);
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      bytes.add(buffer >> bits & 0xff);
    }
  }
  return bytes;
}
