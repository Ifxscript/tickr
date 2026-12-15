import 'solana_web_bridge_stub.dart'
    if (dart.library.js_interop) 'solana_web_bridge_web.dart' as impl;

class WalletConnectResult {
  const WalletConnectResult({
    required this.ok,
    this.address,
    this.providerName,
    this.signedProof = false,
    this.error,
  });

  final bool ok;
  final String? address;
  final String? providerName;
  final bool signedProof;
  final String? error;
}

class DevnetTxResult {
  const DevnetTxResult({
    required this.ok,
    this.signature,
    this.error,
  });

  final bool ok;
  final String? signature;
  final String? error;
}

class PrivyEmailResult {
  const PrivyEmailResult({
    required this.ok,
    this.userId,
    this.email,
    this.name,
    this.error,
  });

  final bool ok;
  final String? userId;
  final String? email;
  final String? name;
  final String? error;
}

class SolanaWebBridge {
  static bool hasBrowserWallet() => impl.hasBrowserWalletImpl();

  static Future<WalletConnectResult> connectBrowserWallet() =>
      impl.connectBrowserWalletImpl();

  static Future<DevnetTxResult> sendDevnetBetTx({
    required String vaultAddress,
    required double stakeSol,
  }) =>
      impl.sendDevnetBetTxImpl(vaultAddress: vaultAddress, stakeSol: stakeSol);

  static Future<PrivyEmailResult> sendPrivyEmailCode(String email) =>
      impl.sendPrivyEmailCodeImpl(email);

  static Future<PrivyEmailResult> verifyPrivyEmailCode(
    String email,
    String code,
  ) =>
      impl.verifyPrivyEmailCodeImpl(email, code);

  static Future<PrivyEmailResult> startPrivyGoogleOAuth() =>
      impl.startPrivyGoogleOAuthImpl();

  static Future<PrivyEmailResult> consumePrivyGoogleCallback() =>
      impl.consumePrivyGoogleCallbackImpl();

  static void openExplorerTx(String signature) =>
      impl.openUrlImpl('https://explorer.solana.com/tx/$signature?cluster=devnet');

  static void openUrl(String url) => impl.openUrlImpl(url);

  static String getRouteHash() => impl.getRouteHashImpl();

  static void setRouteHash(String hash) => impl.setRouteHashImpl(hash);

  static void replaceRouteHash(String hash) => impl.replaceRouteHashImpl(hash);

  static void Function() listenRouteHashChanges(void Function(String hash) onChange) =>
      impl.listenRouteHashChangesImpl(onChange);

  static String? getStorage(String key) => impl.getStorageImpl(key);

  static void setStorage(String key, String value) => impl.setStorageImpl(key, value);

  static void removeStorage(String key) => impl.removeStorageImpl(key);

  static void setChromeBg(String hexColor) => impl.setChromeBgImpl(hexColor);
}
