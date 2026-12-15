import 'dart:convert';
import 'dart:js_interop';
import 'solana_web_bridge.dart';

@JS('tickrSolana.hasProvider')
external bool _jsHasProvider();

@JS('tickrSolana.connect')
external JSPromise<JSString> _jsConnect();

@JS('tickrSolana.sendBetTx')
external JSPromise<JSString> _jsSendBetTx(JSString vaultAddress, JSNumber stakeSol);

@JS('tickrSolana.openUrl')
external void _jsOpenUrl(JSString url);

@JS('tickrSolana.setBottomChromeColor')
external void _jsSetBottomChromeColor(JSString hex);

@JS('tickrPrivy.sendEmailCode')
external JSPromise<JSString> _jsSendEmailCode(JSString email);

@JS('tickrPrivy.verifyEmailCode')
external JSPromise<JSString> _jsVerifyEmailCode(JSString email, JSString code);

@JS('tickrPrivy.startGoogleOAuth')
external JSPromise<JSString> _jsStartGoogleOAuth();

@JS('tickrPrivy.consumeGoogleOAuthCallback')
external JSPromise<JSString> _jsConsumeGoogleCallback();

@JS('window.location.hash')
external JSString get _jsLocationHash;

@JS('window.history.replaceState')
external void _jsHistoryReplaceState(JSAny? state, JSString title, JSString url);

@JS('window.history.pushState')
external void _jsHistoryPushState(JSAny? state, JSString title, JSString url);

@JS('window.addEventListener')
external void _jsWindowAddEventListener(JSString type, JSFunction listener);

@JS('window.removeEventListener')
external void _jsWindowRemoveEventListener(JSString type, JSFunction listener);

@JS('window.localStorage.getItem')
external JSString? _jsStorageGet(JSString key);

@JS('window.localStorage.setItem')
external void _jsStorageSet(JSString key, JSString value);

@JS('window.localStorage.removeItem')
external void _jsStorageRemove(JSString key);

bool hasBrowserWalletImpl() {
  try {
    return _jsHasProvider();
  } catch (_) {
    return false;
  }
}

Future<WalletConnectResult> connectBrowserWalletImpl() async {
  try {
    final raw = (await _jsConnect().toDart).toDart;
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return WalletConnectResult(
      ok: map['ok'] == true,
      address: map['address'] as String?,
      providerName: map['providerName'] as String?,
      signedProof: map['signedProof'] == true,
      error: map['error'] as String?,
    );
  } catch (e) {
    return WalletConnectResult(ok: false, error: 'Wallet error: $e');
  }
}

Future<DevnetTxResult> sendDevnetBetTxImpl({
  required String vaultAddress,
  required double stakeSol,
}) async {
  try {
    final raw =
        (await _jsSendBetTx(vaultAddress.toJS, stakeSol.toJS).toDart).toDart;
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return DevnetTxResult(
      ok: map['ok'] == true,
      signature: map['signature'] as String?,
      error: map['error'] as String?,
    );
  } catch (e) {
    return DevnetTxResult(ok: false, error: 'Devnet tx error: $e');
  }
}

Future<PrivyEmailResult> sendPrivyEmailCodeImpl(String email) async {
  try {
    final raw = (await _jsSendEmailCode(email.toJS).toDart).toDart;
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return PrivyEmailResult(
      ok: map['ok'] == true,
      error: map['error'] as String?,
    );
  } catch (e) {
    return PrivyEmailResult(ok: false, error: 'Privy email error: $e');
  }
}

Future<PrivyEmailResult> verifyPrivyEmailCodeImpl(
  String email,
  String code,
) async {
  try {
    final raw =
        (await _jsVerifyEmailCode(email.toJS, code.toJS).toDart).toDart;
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return PrivyEmailResult(
      ok: map['ok'] == true,
      userId: map['userId'] as String?,
      error: map['error'] as String?,
    );
  } catch (e) {
    return PrivyEmailResult(ok: false, error: 'Privy OTP error: $e');
  }
}

Future<PrivyEmailResult> startPrivyGoogleOAuthImpl() async {
  try {
    // Remember current route hash so returning from Google OAuth lands back on the exact market/tab.
    final currentHash = getRouteHashImpl();
    if (currentHash.isNotEmpty) {
      setStorageImpl('tickr_return_route', currentHash);
    }
    final raw = (await _jsStartGoogleOAuth().toDart).toDart;
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return PrivyEmailResult(
      ok: map['ok'] == true,
      error: map['error'] as String?,
    );
  } catch (e) {
    return PrivyEmailResult(ok: false, error: 'Google OAuth error: $e');
  }
}

Future<PrivyEmailResult> consumePrivyGoogleCallbackImpl() async {
  try {
    final raw = (await _jsConsumeGoogleCallback().toDart).toDart;
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return PrivyEmailResult(
      ok: map['ok'] == true,
      userId: map['userId'] as String?,
      email: map['email'] as String?,
      name: map['name'] as String?,
      error: map['error'] as String?,
    );
  } catch (_) {
    return const PrivyEmailResult(ok: false);
  }
}

void openUrlImpl(String url) {
  try {
    _jsOpenUrl(url.toJS);
  } catch (_) {}
}

String getRouteHashImpl() {
  try {
    return _jsLocationHash.toDart;
  } catch (_) {
    return '';
  }
}

void setRouteHashImpl(String hash) {
  try {
    final normalized = hash.startsWith('#') ? hash : '#$hash';
    if (getRouteHashImpl() == normalized) return;
    _jsHistoryPushState(null, ''.toJS, normalized.toJS);
  } catch (_) {}
}

void replaceRouteHashImpl(String hash) {
  try {
    final normalized = hash.startsWith('#') ? hash : '#$hash';
    _jsHistoryReplaceState(null, ''.toJS, normalized.toJS);
  } catch (_) {}
}

void Function() listenRouteHashChangesImpl(void Function(String hash) onChange) {
  final jsCallback = ((JSAny? _) {
    onChange(getRouteHashImpl());
  }).toJS;
  try {
    _jsWindowAddEventListener('popstate'.toJS, jsCallback);
    _jsWindowAddEventListener('hashchange'.toJS, jsCallback);
  } catch (_) {}
  return () {
    try {
      _jsWindowRemoveEventListener('popstate'.toJS, jsCallback);
      _jsWindowRemoveEventListener('hashchange'.toJS, jsCallback);
    } catch (_) {}
  };
}

String? getStorageImpl(String key) {
  try {
    return _jsStorageGet(key.toJS)?.toDart;
  } catch (_) {
    return null;
  }
}

void setStorageImpl(String key, String value) {
  try {
    _jsStorageSet(key.toJS, value.toJS);
  } catch (_) {}
}

void removeStorageImpl(String key) {
  try {
    _jsStorageRemove(key.toJS);
  } catch (_) {}
}

void setChromeBgImpl(String hexColor) {
  try {
    _jsSetBottomChromeColor(hexColor.toJS);
  } catch (_) {}
}
