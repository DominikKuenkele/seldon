import 'package:flutter_test/flutter_test.dart';
import 'package:seldon/models/auth.dart';

AccountSecurity security({
  bool password = false,
  bool authenticator = false,
  int passkeys = 0,
}) => AccountSecurity(
  hasPassword: password,
  hasAuthenticator: authenticator,
  passkeys: [
    for (var i = 0; i < passkeys; i++) PasskeyInfo(id: '$i', name: 'key $i'),
  ],
);

void main() {
  test('password and authenticator alone can drop neither', () {
    final account = security(password: true, authenticator: true);

    expect(account.canRemovePassword, isFalse);
    expect(account.canRemoveAuthenticator, isFalse);
  });

  test('a passkey lets the password and authenticator go', () {
    final account = security(password: true, authenticator: true, passkeys: 1);

    expect(account.canRemovePassword, isTrue);
    expect(account.canRemoveAuthenticator, isTrue);
    expect(account.canRemovePasskey, isTrue);
  });

  test('the only passkey stays unless password and authenticator remain', () {
    expect(security(passkeys: 1).canRemovePasskey, isFalse);
    expect(security(password: true, passkeys: 1).canRemovePasskey, isFalse);
    expect(security(passkeys: 2).canRemovePasskey, isTrue);
  });
}
