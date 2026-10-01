import 'dart:js_interop';

@JS('SeldonPasskeys')
external _SeldonPasskeys get _passkeys;

extension type _SeldonPasskeys(JSObject _) implements JSObject {
  external JSPromise<JSString> create(JSString options);
  external JSPromise<JSString> get(JSString options);
}

Future<String> callBrowser(String method, String options) async {
  final answer = method == 'create'
      ? _passkeys.create(options.toJS)
      : _passkeys.get(options.toJS);
  return (await answer.toDart).toDart;
}
