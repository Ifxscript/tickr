import 'solana_web_bridge.dart';

bool hasBrowserWalletImpl() => false;

Future<WalletConnectResult> connectBrowserWalletImpl() async {
  return const WalletConnectResult(
    ok: false,
    error: 'Browser wallet extension is available on Web. Use Instant Devnet Wallet here.',
  );
}

Future<DevnetTxResult> sendDevnetBetTxImpl({
  required String vaultAddress,
  required double stakeSol,
}) async {
  return const DevnetTxResult(
    ok: false,
    error: 'Browser wallet signing is available on Web.',
  );
}

Future<PrivyEmailResult> sendPrivyEmailCodeImpl(String email) async {
  return const PrivyEmailResult(
    ok: false,
    error: 'Privy Email OTP is available on Web.',
  );
}

Future<PrivyEmailResult> verifyPrivyEmailCodeImpl(
  String email,
  String code,
) async {
  return const PrivyEmailResult(
    ok: false,
    error: 'Privy Email OTP is available on Web.',
  );
}

Future<PrivyEmailResult> startPrivyGoogleOAuthImpl() async {
  return const PrivyEmailResult(
    ok: false,
    error: 'Privy Google OAuth is available on Web.',
  );
}

Future<PrivyEmailResult> consumePrivyGoogleCallbackImpl() async {
  return const PrivyEmailResult(ok: false);
}

void openUrlImpl(String url) {}

String getRouteHashImpl() => '';

void setRouteHashImpl(String hash) {}

void replaceRouteHashImpl(String hash) {}

void Function() listenRouteHashChangesImpl(void Function(String hash) onChange) => () {};

String? getStorageImpl(String key) => null;

void setStorageImpl(String key, String value) {}

void removeStorageImpl(String key) {}

void setChromeBgImpl(String hexColor) {}
