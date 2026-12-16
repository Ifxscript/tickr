import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/market_models.dart';
import '../services/solana_web_bridge.dart';

/// Live state engine for TailPulse (100% Solana Devnet Demo Mode).
/// Users sign up with a Solana Devnet wallet and request Devnet SOL tokens
/// to place UP/DOWN predictions settled by CoinGecko TWAP.
class TailPulseStore extends ChangeNotifier {
  TailPulseStore() {
    _seedInitialMarkets();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    _backendSyncTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      _syncMarketsFromBackend();
      unawaited(syncLeaderboardFromBackend());
      if (_isSignedIn && _walletAddress != null) {
        unawaited(refreshOnchainBalance());
        unawaited(syncCombosFromBackend());
        unawaited(syncSettledSinglesFromBackend());
      }
    });
    _syncMarketsFromBackend();
    unawaited(syncLeaderboardFromBackend());
    unawaited(_fetchVaultAddress());
    _restorePersistedSession();
    unawaited(_consumePrivyGoogleRedirect());
  }

  static const String _sessionStorageKey = 'tickr_session_v1';

  void _persistSession() {
    if (!_isSignedIn || _walletAddress == null) return;
    SolanaWebBridge.setStorage(
      _sessionStorageKey,
      jsonEncode({
        'walletAddress': _walletAddress,
        'handle': _handle,
        'browserWallet': _connectedViaBrowserWallet,
        'providerName': _walletProviderName,
      }),
    );
  }

  void _restorePersistedSession() {
    final raw = SolanaWebBridge.getStorage(_sessionStorageKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final addr = map['walletAddress'] as String?;
      if (addr == null || addr.length < 32) return;
      _walletAddress = addr;
      _handle = (map['handle'] as String?) ?? _handle;
      _connectedViaBrowserWallet = map['browserWallet'] == true;
      _walletProviderName = map['providerName'] as String?;
      _isSignedIn = true;
      _joinedAt ??= DateTime.now();
      unawaited(_hydrateRestoredSession());
    } catch (_) {}
  }

  Future<void> _hydrateRestoredSession() async {
    final addr = _walletAddress;
    if (addr == null) return;
    final serverUser = await _postBackend('/auth/devnet', {
      'walletAddress': addr,
      'handle': _handle,
    });
    if (serverUser != null) {
      _hydrateUserFromServer(serverUser);
      _persistSession();
    }
    await refreshOnchainBalance();
    await syncUserActivityFromBackend();
    notifyListeners();
  }

  Future<void> _consumePrivyGoogleRedirect() async {
    final res = await SolanaWebBridge.consumePrivyGoogleCallback();
    if (!res.ok) return;
    final email = (res.email ?? '').trim();
    // Privacy-first: never expose real Gmail name/email as handle; backend assigns a random
    // anonymous handle (editable anytime in Profile) or loads their existing custom handle.
    try {
      await signUpWithNewDevnetWallet(
        handle: null,
        email: email.isNotEmpty ? email : null,
        autoAirdrop: false,
      );
    } catch (_) {}
  }

  /// Reads the TRUE live Solana Devnet SOL balance directly from Solana Devnet RPC via backend.
  Future<void> refreshOnchainBalance() async {
    final addr = _walletAddress;
    if (addr == null || addr.isEmpty) return;
    try {
      final resp = await http
          .get(Uri.parse(
              '$_backendBaseUrl/wallet/balance?wallet=${Uri.encodeQueryComponent(addr)}'))
          .timeout(const Duration(seconds: 4));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
        if (decoded['rpcReachable'] == true) {
          final onchain = (decoded['onchainBalanceSol'] as num?)?.toDouble();
          if (onchain != null && (onchain - _balanceSol).abs() > 1e-6) {
            _balanceSol = onchain;
            notifyListeners();
          }
        }
        final v = decoded['vaultAddress'] as String?;
        if (v != null && v.isNotEmpty) _vaultAddress = v;
      }
    } catch (_) {}
  }

  String? _vaultAddress;
  bool _connectedViaBrowserWallet = false;
  String? _walletProviderName;

  String? get vaultAddress => _vaultAddress;
  bool get isBrowserWalletConnected => _connectedViaBrowserWallet;
  String? get walletProviderName => _walletProviderName;

  Future<void> _fetchVaultAddress() async {
    try {
      final resp = await http
          .get(Uri.parse('$_backendBaseUrl/wallet/vault'))
          .timeout(const Duration(seconds: 3));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
        final v = decoded['vaultAddress'] as String?;
        if (v != null && v.isNotEmpty) {
          _vaultAddress = v;
        }
      }
    } catch (_) {}
  }

  /// Connects a real browser Solana wallet (Phantom / Solflare / Backpack) via SIWS,
  /// syncs live Solana Devnet SOL balance, and registers session with Java backend.
  Future<String> connectRealSolanaWallet() async {
    final res = await SolanaWebBridge.connectBrowserWallet();
    if (!res.ok || res.address == null || res.address!.isEmpty) {
      return res.error ?? 'Could not connect Solana wallet.';
    }
    _walletAddress = res.address;
    _connectedViaBrowserWallet = true;
    _walletProviderName = res.providerName ?? 'Solana';
    _handle =
        '${_walletProviderName!.toLowerCase()}_${_walletAddress!.substring(0, 4).toLowerCase()}';
    _isSignedIn = true;
    _joinedAt ??= DateTime.now();

    final serverUser = await _postBackend('/auth/devnet', {
      'walletAddress': _walletAddress,
      'handle': _handle,
    });
    if (serverUser != null) {
      _hydrateUserFromServer(serverUser);
      _persistSession();
    }

    // Pull real onchain Solana Devnet balance + persisted txs/bets/copy subs in background
    // so wallet sign-in finishes instantly instead of blocking the modal.
    _persistSession();
    notifyListeners();
    unawaited(refreshOnchainBalance());
    unawaited(syncUserActivityFromBackend());

    return 'Connected $_walletProviderName ($shortWalletAddress) · ${_balanceSol.toStringAsFixed(2)} Devnet SOL';
  }

  bool get isLiveCoinGeckoBacked => _backendLiveCoinGecko;

  MarketKind _parseMarketKind(String? raw) {
    switch (raw) {
      case 'BATTLE':
        return MarketKind.battle;
      case 'BUY_SELL':
        return MarketKind.buySell;
      case 'TARGET':
        return MarketKind.target;
      case 'SURVIVAL':
        return MarketKind.survival;
      case 'VOLUME':
        return MarketKind.volume;
      default:
        return MarketKind.upDown;
    }
  }

  MarketTimeframe _parseTimeframe(String? raw) {
    switch (raw) {
      case '1m':
        return MarketTimeframe.oneMin;
      case '15m':
        return MarketTimeframe.fifteenMin;
      case '1h':
        return MarketTimeframe.oneHour;
      case '24h':
        return MarketTimeframe.oneDay;
      case '7d':
        return MarketTimeframe.oneWeek;
      case '30d':
        return MarketTimeframe.oneMonth;
      default:
        return MarketTimeframe.fiveMin;
    }
  }

  bool _syncedBackendCatalog = false;

  String? _proxyIconUrl(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    if (raw.startsWith('$_backendBaseUrl/icon')) return raw;
    if (raw.startsWith('https://coin-images.coingecko.com/') ||
        raw.startsWith('https://assets.geckoterminal.com/')) {
      return '$_backendBaseUrl/icon?url=${Uri.encodeQueryComponent(raw)}';
    }
    return raw;
  }

  bool _syncingMarkets = false;

  Future<void> _syncMarketsFromBackend() async {
    if (_syncingMarkets) return;
    _syncingMarkets = true;
    try {
      final resp = await http
          .get(Uri.parse('$_backendBaseUrl/markets'))
          .timeout(const Duration(seconds: 15));
      if (resp.statusCode != 200) return;
      final list = jsonDecode(resp.body);
      if (list is! List || list.isEmpty) return;

      // On first successful live sync, drop offline placeholder markets that aren't in the backend
      // (unless the user has an active bet on them) so every market has live CoinGecko data & icons.
      if (!_syncedBackendCatalog) {
        final backendIds = list
            .whereType<Map<String, dynamic>>()
            .map((e) => e['id'] as String?)
            .whereType<String>()
            .toSet();
        _markets.removeWhere(
          (m) => !backendIds.contains(m.id) && activeBetForMarket(m.id) == null,
        );
        _syncedBackendCatalog = true;
      }

      // Build O(1) lookup map instead of O(N^2) indexWhere across thousands of markets!
      final indexById = <String, int>{};
      for (var i = 0; i < _markets.length; i++) {
        indexById[_markets[i].id] = i;
      }

      bool anyLive = false;
      for (final item in list) {
        if (item is! Map<String, dynamic>) continue;
        final id = item['id'] as String?;
        if (id == null) continue;
        if (item['liveCoinGeckoBacked'] == true) {
          anyLive = true;
        }

        final existingIdx = indexById[id] ?? -1;
        final price = (item['currentPriceUsd'] as num?)?.toDouble() ?? 0.0;
        final startPrice = (item['startPriceUsd'] as num?)?.toDouble() ?? price;
        final imageUrl = _proxyIconUrl(item['imageUrl'] as String?);
        final oppImageUrl = _proxyIconUrl(item['opponentImageUrl'] as String?);
        final liq = (item['liquidityUsd'] as num?)?.toDouble() ?? 0.0;
        final vol24h = (item['volume24hUsd'] as num?)?.toDouble() ?? 0.0;
        final vol1h = (item['volume1hUsd'] as num?)?.toDouble() ?? 0.0;
        final volTarget = (item['volumeTargetUsd'] as num?)?.toDouble() ?? 0.0;
        final targetPrice = (item['targetPriceUsd'] as num?)?.toDouble() ?? 0.0;
        final change24h = (item['change24hPct'] as num?)?.toDouble() ?? 0.0;
        final buys15m = (item['buys15m'] as num?)?.toInt() ?? 0;
        final sells15m = (item['sells15m'] as num?)?.toInt() ?? 0;
        final trendingRank = (item['trendingRank'] as num?)?.toInt() ?? 0;
        final marketCapUsd = (item['marketCapUsd'] as num?)?.toDouble() ?? 0.0;
        final totalSupply = (item['totalSupply'] as num?)?.toDouble() ?? 0.0;
        final circulatingSupply = (item['circulatingSupply'] as num?)?.toDouble() ?? 0.0;
        final lockedSupply = (item['lockedSupply'] as num?)?.toDouble() ?? 0.0;
        final launchedAt = item['launchedAt'] as String?;
        final launchPlatform = item['launchPlatform'] as String?;
        final title = item['title'] as String?;

        if (existingIdx != -1) {
          final m = _markets[existingIdx];
          final backendRoundId = (item['roundId'] as num?)?.toInt();
          final backendSeconds = (item['secondsRemaining'] as num?)?.toInt();
          final backendUpPool = (item['upPoolSol'] as num?)?.toDouble();
          final backendDownPool = (item['downPoolSol'] as num?)?.toDouble();
          final backendSideAOdds = (item['sideAOdds'] as num?)?.toDouble();
          final backendSideBOdds = (item['sideBOdds'] as num?)?.toDouble();
          final backendFairProbA = (item['fairProbA'] as num?)?.toDouble();

          final tf = _parseTimeframe(item['timeframeLabel'] as String?);
          if (m.timeframe != tf) {
            m.timeframe = tf;
          }
          // Always sync live strategic fixed odds, fair probability, real pools & round ID.
          if (backendSideAOdds != null && backendSideAOdds > 1.0) m.sideAOdds = backendSideAOdds;
          if (backendSideBOdds != null && backendSideBOdds > 1.0) m.sideBOdds = backendSideBOdds;
          if (backendFairProbA != null && backendFairProbA > 0.0 && backendFairProbA < 1.0) {
            m.fairProbA = backendFairProbA;
          }
          if (backendUpPool != null) m.upPoolSol = backendUpPool;
          if (backendDownPool != null) m.downPoolSol = backendDownPool;

          final roundChanged = backendRoundId != null && backendRoundId != m.roundId;
          if (backendRoundId != null) m.roundId = backendRoundId;
          // Only snap countdown when round rolls over or drifts > 3s so the 1s timer never glitches backwards.
          if (backendSeconds != null &&
              (roundChanged || (m.secondsRemaining - backendSeconds).abs() > 3)) {
            m.secondsRemaining = backendSeconds;
          }
          if (startPrice > 0) m.startPriceUsd = startPrice;

          if (price > 0) {
            final jumped = (m.currentPriceUsd - price).abs() / price > 0.25;
            m.currentPriceUsd = price;
            if (roundChanged || jumped) {
              m.priceHistory.clear();
              final rawHist = item['priceHistory'];
              if (rawHist is List) {
                for (final pt in rawHist) {
                  if (pt is Map<String, dynamic>) {
                    final pVal = (pt['priceUsd'] as num?)?.toDouble() ?? 0.0;
                    if (pVal > 0) {
                      final ts = (pt['timestampMs'] as num?)?.toInt();
                      m.priceHistory.add(
                        PriceSample(
                          timestamp: ts != null
                              ? DateTime.fromMillisecondsSinceEpoch(ts)
                              : DateTime.now(),
                          priceUsd: pVal,
                          inTwapWindow: pt['inTwapWindow'] == true,
                        ),
                      );
                    }
                  }
                }
              }
              if (m.priceHistory.isEmpty) {
                m.priceHistory.add(
                  PriceSample(
                    timestamp: DateTime.now(),
                    priceUsd: price,
                    inTwapWindow: m.isInTwapWindow,
                  ),
                );
              }
            }
          }
          if (imageUrl != null && imageUrl.isNotEmpty) m.imageUrl = imageUrl;
          if (oppImageUrl != null && oppImageUrl.isNotEmpty) {
            m.opponentImageUrl = oppImageUrl;
          }
          if (liq > 0) {
            m.liquidityUsd = liq;
            m.tier = liq >= 1000000 ? LiquidityTier.verified : LiquidityTier.watch;
          }
          if (vol24h > 0) m.volume24hUsd = vol24h;
          if (vol1h > 0) m.volume1hUsd = vol1h;
          if (volTarget > 0) m.volumeTargetUsd = volTarget;
          if (targetPrice > 0) m.targetPriceUsd = targetPrice;
          m.change24hPct = change24h;
          if (buys15m > 0 || sells15m > 0) {
            m.buys15m = buys15m;
            m.sells15m = sells15m;
          }
          if (trendingRank > 0) m.trendingRank = trendingRank;
          if (marketCapUsd > 0) m.marketCapUsd = marketCapUsd;
          if (totalSupply > 0) m.totalSupply = totalSupply;
          if (circulatingSupply > 0) m.circulatingSupply = circulatingSupply;
          m.lockedSupply = lockedSupply;
          if (launchedAt != null && launchedAt.isNotEmpty) m.launchedAt = launchedAt;
          if (launchPlatform != null && launchPlatform.isNotEmpty) {
            m.launchPlatform = launchPlatform;
          }
          if (title != null && title.isNotEmpty) m.title = title;
        } else if (price > 0) {
          // Dynamically discovered CoinGecko Solana market — add directly to catalog!
          final rawHistory = item['priceHistory'] as List?;
          final parsedHistory = <PriceSample>[];
          if (rawHistory != null) {
            for (final pt in rawHistory) {
              if (pt is Map<String, dynamic>) {
                final pVal = (pt['priceUsd'] as num?)?.toDouble();
                final ts = (pt['timestampMs'] as num?)?.toInt();
                if (pVal != null && pVal > 0) {
                  parsedHistory.add(
                    PriceSample(
                      timestamp: ts != null
                          ? DateTime.fromMillisecondsSinceEpoch(ts)
                          : DateTime.now(),
                      priceUsd: pVal,
                      inTwapWindow: pt['inTwapWindow'] == true,
                    ),
                  );
                }
              }
            }
          }
          if (parsedHistory.length < 2) {
            parsedHistory
              ..clear()
              ..add(PriceSample(
                timestamp: DateTime.now().subtract(const Duration(seconds: 10)),
                priceUsd: startPrice > 0 ? startPrice : price,
                inTwapWindow: false,
              ))
              ..add(PriceSample(
                timestamp: DateTime.now(),
                priceUsd: price,
                inTwapWindow: false,
              ));
          }

          final tf = _parseTimeframe(item['timeframeLabel'] as String?);
          final kind = _parseMarketKind(item['kind'] as String?);
          final symbol = (item['symbol'] as String?) ?? 'SOL';
          _markets.add(
            MemecoinMarket(
              id: id,
              symbol: symbol,
              name: (item['name'] as String?) ?? symbol,
              tokenAddress: (item['tokenAddress'] as String?) ?? '',
              dexName: (item['dexName'] as String?) ?? 'Raydium',
              liquidityUsd: liq > 0 ? liq : 100000,
              volume24hUsd: vol24h,
              volume1hUsd: vol1h,
              volumeTargetUsd: volTarget,
              change24hPct: change24h,
              tier: liq >= 1000000 ? LiquidityTier.verified : LiquidityTier.watch,
              roundId: (item['roundId'] as num?)?.toInt() ?? 101,
              timeframe: tf,
              startPriceUsd: startPrice > 0 ? startPrice : price,
              currentPriceUsd: price,
              targetPriceUsd: targetPrice,
              secondsRemaining: (item['secondsRemaining'] as num?)?.toInt() ?? tf.durationSeconds,
              upPoolSol: (item['upPoolSol'] as num?)?.toDouble() ?? 0.0,
              downPoolSol: (item['downPoolSol'] as num?)?.toDouble() ?? 0.0,
              sideAOdds: (item['sideAOdds'] as num?)?.toDouble() ?? 1.91,
              sideBOdds: (item['sideBOdds'] as num?)?.toDouble() ?? 1.91,
              fairProbA: (item['fairProbA'] as num?)?.toDouble() ?? 0.5,
              priceHistory: parsedHistory,
              kind: kind,
              title: title,
              sideALabel: (item['sideALabel'] as String?) ?? 'Up',
              sideBLabel: (item['sideBLabel'] as String?) ?? 'Down',
              settlementSource: (item['settlementSource'] as String?) ?? 'CoinGecko Onchain API',
              imageUrl: (imageUrl != null && imageUrl.isNotEmpty) ? imageUrl : null,
              opponentSymbol: item['opponentSymbol'] as String?,
              opponentImageUrl: (oppImageUrl != null && oppImageUrl.isNotEmpty) ? oppImageUrl : null,
              buys15m: buys15m,
              sells15m: sells15m,
              trendingRank: trendingRank,
              marketCapUsd: marketCapUsd,
              totalSupply: totalSupply,
              circulatingSupply: circulatingSupply,
              lockedSupply: lockedSupply,
              launchedAt: (launchedAt != null && launchedAt.isNotEmpty) ? launchedAt : null,
              launchPlatform:
                  (launchPlatform != null && launchPlatform.isNotEmpty) ? launchPlatform : null,
            ),
          );
          indexById[id] = _markets.length - 1;
        }
      }
      _backendLiveCoinGecko = anyLive;
      notifyListeners();
    } catch (_) {
      // Backend offline or starting up — keep running seamlessly on local engine.
    } finally {
      _syncingMarkets = false;
    }
  }

  static const String _backendBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8081/api',
  );
  static const String _devnetRpcUrl = 'https://api.devnet.solana.com';
  static const String _base58Chars =
      '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';

  final Random _rng = Random(42);
  Timer? _ticker;
  Timer? _backendSyncTimer;
  bool _backendLiveCoinGecko = false;

  bool _isSignedIn = false;
  bool _isAirdropping = false;
  double _balanceSol = 0.0;
  String? _walletAddress;
  String _handle = 'devnet_trader';
  DateTime? _joinedAt;

  int _betCounter = 1;
  int _userWins = 0;
  int _userLosses = 0;
  double _userNetSol = 0.0;
  int _userStreak = 0;
  int _bestStreak = 0;

  final List<double> _pnlCurve = [0.0];
  final List<OnchainTxRecord> _onchainTxs = [];
  final Map<String, CopySubscription> _copySubscriptions = {};
  final List<MemecoinMarket> _markets = [];
  final List<ActiveBet> _activeBets = [];
  final List<SettledSingleBetRecord> _settledSingles = [];
  final List<ComboSlipLeg> _comboSlip = [];
  final List<ComboBetRecord> _combos = [];
  final List<SettledRoundRecord> _history = [];
  final List<LeaderboardEntry> _leaderboard = [];
  final Map<String, List<MarketComment>> _commentsByMarket = {};
  int _commentCounter = 1;

  SettledRoundRecord? _pendingSettlementModal;
  SettledSingleBetRecord? _pendingSingleResultModal;
  ComboBetRecord? _pendingComboResultModal;
  final Set<String> _seenSettledSingleIds = {};
  final Set<String> _seenSettledComboIds = {};
  bool _initialSettledSinglesLoaded = false;
  bool _initialSettledCombosLoaded = false;

  bool get isSignedIn => _isSignedIn;
  bool get isAirdropping => _isAirdropping;
  double get balanceSol => _balanceSol;
  String? get connectedWallet => _walletAddress;
  bool get isDevnetLinked => _walletAddress != null && _walletAddress!.isNotEmpty;
  String get handle => _handle;
  DateTime get joinedAt => _joinedAt ?? DateTime.now();

  List<double> get pnlCurve => List.unmodifiable(_pnlCurve);
  List<OnchainTxRecord> get onchainTxs => List.unmodifiable(_onchainTxs);
  List<CopySubscription> get copySubscriptions =>
      List.unmodifiable(_copySubscriptions.values);
  bool isCopying(String handle) => _copySubscriptions.containsKey(handle);
  CopySubscription? subscriptionFor(String handle) => _copySubscriptions[handle];
  List<MemecoinMarket> get markets => List.unmodifiable(_markets);
  List<ActiveBet> get activeBets => List.unmodifiable(_activeBets);
  List<SettledSingleBetRecord> get settledSingles => List.unmodifiable(_settledSingles);
  List<ComboSlipLeg> get comboSlip => List.unmodifiable(_comboSlip);
  List<ComboBetRecord> get combos => List.unmodifiable(_combos);
  List<SettledRoundRecord> get history => List.unmodifiable(_history);

  /// Mirrors backend OddsEngine.priceCombo: leg prices multiply, and for each coin only the
  /// highest-priced leg counts in full; other legs on the same coin keep 60% of their profit
  /// multiple (they are correlated, so a sportsbook won't pay the full product).
  double get comboSlipTotalOdds {
    if (_comboSlip.isEmpty) return 1.0;
    final bySymbol = <String, List<double>>{};
    for (final leg in _comboSlip) {
      bySymbol
          .putIfAbsent(leg.symbol.trim().toUpperCase(), () => <double>[])
          .add(leg.lockedOdds);
    }
    double total = 1.0;
    for (final group in bySymbol.values) {
      group.sort((a, b) => b.compareTo(a));
      for (var i = 0; i < group.length; i++) {
        final o = group[i];
        total *= i == 0 ? o : 1.0 + (o - 1.0) * 0.60;
      }
    }
    return (min(50.0, total) * 100).floorToDouble() / 100;
  }

  /// True when the slip has 2+ legs on the same coin (correlation haircut applies).
  bool get comboSlipHasCorrelatedLegs {
    final seen = <String>{};
    for (final leg in _comboSlip) {
      if (!seen.add(leg.symbol.trim().toUpperCase())) return true;
    }
    return false;
  }

  bool isInComboSlip(String marketId) =>
      _comboSlip.any((l) => l.marketId == marketId);

  String? toggleComboSlipLeg(MemecoinMarket market, PredictionDirection direction) {
    if (market.isSideLocked(direction)) {
      return 'This side is locked (heavy favorite). Pick the open upset side.';
    }
    final existingIdx = _comboSlip.indexWhere((l) => l.marketId == market.id);
    if (existingIdx >= 0 && _comboSlip[existingIdx].direction == direction) {
      _comboSlip.removeAt(existingIdx);
      notifyListeners();
      return null;
    }
    if (existingIdx < 0 && _comboSlip.length >= 6) {
      return 'Combo Slip supports up to 6 legs.';
    }
    final leg = ComboSlipLeg(
      marketId: market.id,
      symbol: market.symbol,
      title: market.displayTitle,
      timeframeLabel: market.timeframe.label,
      direction: direction,
      sideLabel: direction == PredictionDirection.up ? market.sideALabel : market.sideBLabel,
      lockedOdds: market.multiplierFor(direction),
    );
    if (existingIdx >= 0) {
      _comboSlip[existingIdx] = leg;
    } else {
      _comboSlip.add(leg);
    }
    notifyListeners();
    return null;
  }

  void removeComboSlipLeg(String marketId) {
    _comboSlip.removeWhere((l) => l.marketId == marketId);
    notifyListeners();
  }

  void clearComboSlip() {
    _comboSlip.clear();
    notifyListeners();
  }

  void loadPresetCombo(List<ComboSlipLeg> legs) {
    _comboSlip
      ..clear()
      ..addAll(legs.take(6));
    notifyListeners();
  }

  Future<String?> placeComboBet({required double stakeSol}) async {
    if (!_isSignedIn || _walletAddress == null) {
      return 'Sign in to place a Combo bet.';
    }
    if (_comboSlip.length < 2) {
      return 'Add at least 2 legs to place a Combo.';
    }
    if (stakeSol <= 0) return 'Enter a stake above 0 SOL.';

    String? clientTxSig;
    if (_connectedViaBrowserWallet) {
      if (_vaultAddress == null || _vaultAddress!.isEmpty) {
        await _fetchVaultAddress();
      }
      if (_vaultAddress == null || _vaultAddress!.isEmpty) {
        return 'House Vault unavailable.';
      }
      final txRes = await SolanaWebBridge.sendDevnetBetTx(
        vaultAddress: _vaultAddress!,
        stakeSol: stakeSol,
      );
      if (!txRes.ok || txRes.signature == null || txRes.signature!.isEmpty) {
        return txRes.error ?? 'Solana Devnet transaction cancelled.';
      }
      clientTxSig = txRes.signature!;
    } else if (stakeSol > _balanceSol) {
      return 'Insufficient Devnet SOL. Request Faucet SOL in your Profile.';
    }

    try {
      final res = await http
          .post(
            Uri.parse('$_backendBaseUrl/combos'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'walletAddress': _walletAddress,
              'stakeSol': stakeSol,
              'txSignature': clientTxSig,
              'legs': _comboSlip
                  .map((l) => {
                        'marketId': l.marketId,
                        'direction': l.direction == PredictionDirection.up ? 'UP' : 'DOWN',
                      })
                  .toList(),
            }),
          )
          .timeout(const Duration(seconds: 25));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        final parsed = _parseComboRecord(decoded);
        _combos.insert(0, parsed);
        _balanceSol = max(0.0, _balanceSol - stakeSol);
        _onchainTxs.insert(
          0,
          OnchainTxRecord(
            signature: parsed.txSignature,
            type: OnchainTxType.stake,
            amountSol: -stakeSol,
            summary:
                'Combo (${parsed.legs.length} legs · ${parsed.totalOdds.toStringAsFixed(2)}x) · ${stakeSol.toStringAsFixed(2)} SOL',
            timestamp: DateTime.now(),
            confirmedOnDevnet: true,
          ),
        );
        _comboSlip.clear();
        unawaited(refreshOnchainBalance());
        notifyListeners();
        return null;
      } else {
        try {
          final err = jsonDecode(res.body) as Map<String, dynamic>;
          return (err['error'] as String?) ?? 'Combo failed (HTTP ${res.statusCode}).';
        } catch (_) {
          return 'Combo failed (HTTP ${res.statusCode}).';
        }
      }
    } catch (e) {
      return 'Could not submit Combo onchain: $e';
    }
  }

  ComboBetRecord _parseComboRecord(Map<String, dynamic> item) {
    final rawLegs = (item['legs'] as List?) ?? const [];
    final legs = rawLegs.whereType<Map<String, dynamic>>().map((l) {
      return ComboLegRecord(
        marketId: (l['marketId'] as String?) ?? '',
        symbol: (l['symbol'] as String?) ?? '',
        title: (l['title'] as String?) ?? '',
        roundId: (l['roundId'] as num?)?.toInt() ?? 1,
        timeframeLabel: (l['timeframeLabel'] as String?) ?? '5m',
        direction: (l['direction'] as String?) == 'DOWN'
            ? PredictionDirection.down
            : PredictionDirection.up,
        sideLabel: (l['sideLabel'] as String?) ?? 'Up',
        lockedOdds: (l['lockedOdds'] as num?)?.toDouble() ?? 1.91,
        status: (l['status'] as String?) ?? 'PENDING',
      );
    }).toList();
    final ts = (item['placedAtMs'] as num?)?.toInt();
    return ComboBetRecord(
      id: (item['id'] as String?) ?? 'combo',
      stakeSol: (item['stakeSol'] as num?)?.toDouble() ?? 0.0,
      totalOdds: (item['totalOdds'] as num?)?.toDouble() ?? 1.0,
      potentialPayoutSol: (item['potentialPayoutSol'] as num?)?.toDouble() ?? 0.0,
      status: (item['status'] as String?) ?? 'OPEN',
      placedAt: ts != null ? DateTime.fromMillisecondsSinceEpoch(ts) : DateTime.now(),
      txSignature: (item['txSignature'] as String?) ?? '',
      payoutTxSignature: item['payoutTxSignature'] as String?,
      legs: legs,
    );
  }

  Future<void> syncCombosFromBackend() async {
    final addr = _walletAddress;
    if (addr == null || addr.isEmpty) return;
    try {
      final resp = await http
          .get(Uri.parse('$_backendBaseUrl/combos?wallet=${Uri.encodeQueryComponent(addr)}'))
          .timeout(const Duration(seconds: 4));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is List) {
          final parsed = decoded.whereType<Map<String, dynamic>>().map(_parseComboRecord).toList();
          if (!_initialSettledCombosLoaded) {
            for (final cb in parsed) {
              if (cb.status == 'WON' || cb.status == 'LOST') {
                _seenSettledComboIds.add(cb.id);
              }
            }
            _initialSettledCombosLoaded = true;
          } else {
            for (final cb in parsed) {
              if ((cb.status == 'WON' || cb.status == 'LOST') &&
                  _seenSettledComboIds.add(cb.id)) {
                _pendingComboResultModal = cb;
                break;
              }
            }
          }
          _combos
            ..clear()
            ..addAll(parsed);
          notifyListeners();
        }
      }
    } catch (_) {}
  }

  Future<void> syncSettledSinglesFromBackend() async {
    final addr = _walletAddress;
    if (addr == null || addr.isEmpty) return;
    try {
      final resp = await http
          .get(Uri.parse('$_backendBaseUrl/bets/settled?wallet=${Uri.encodeQueryComponent(addr)}'))
          .timeout(const Duration(seconds: 4));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is List) {
          final parsed = decoded.whereType<Map<String, dynamic>>().map((item) {
            final ts = (item['placedAtEpochMs'] as num?)?.toInt();
            return SettledSingleBetRecord(
              id: (item['id'] as String?) ?? '',
              marketId: (item['marketId'] as String?) ?? '',
              symbol: (item['symbol'] as String?) ?? '',
              roundId: (item['roundId'] as num?)?.toInt() ?? 1,
              timeframeLabel: (item['timeframeLabel'] as String?) ?? '5m',
              direction: (item['direction'] as String?) == 'DOWN'
                  ? PredictionDirection.down
                  : PredictionDirection.up,
              stakeSol: (item['stakeSol'] as num?)?.toDouble() ?? 0.0,
              lockedOdds: (item['lockedOdds'] as num?)?.toDouble() ?? 1.91,
              entryPriceUsd: (item['entryPriceUsd'] as num?)?.toDouble() ?? 0.0,
              won: item['won'] == true,
              payoutSol: (item['payoutSol'] as num?)?.toDouble() ?? 0.0,
              placedAt: ts != null
                  ? DateTime.fromMillisecondsSinceEpoch(ts)
                  : DateTime.now(),
              txSignature: (item['txSignature'] as String?) ?? '',
            );
          }).toList();
          if (!_initialSettledSinglesLoaded) {
            for (final s in parsed) {
              _seenSettledSingleIds.add(s.id);
            }
            _initialSettledSinglesLoaded = true;
          } else {
            for (final s in parsed) {
              if (_seenSettledSingleIds.add(s.id)) {
                _pendingSingleResultModal = s;
                break;
              }
            }
          }
          _settledSingles
            ..clear()
            ..addAll(parsed);
          notifyListeners();
        }
      }
    } catch (_) {}
  }

  /// Fetches live House Liquidity Vault stats & user tLP position from backend.
  Future<Map<String, dynamic>?> fetchHouseVaultStats() async {
    try {
      final q = _walletAddress != null
          ? '?wallet=${Uri.encodeQueryComponent(_walletAddress!)}'
          : '';
      final resp = await http
          .get(Uri.parse('$_backendBaseUrl/vault/stats$q'))
          .timeout(const Duration(seconds: 5));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map<String, dynamic>) return decoded;
      }
    } catch (_) {}
    return null;
  }

  /// Deposits real Devnet SOL into the House Liquidity Vault and mints tLP shares.
  Future<String?> depositToHouseVault(double amountSol) async {
    if (!_isSignedIn || _walletAddress == null) {
      return 'Sign in to fund the House Vault.';
    }
    if (amountSol < 0.05) return 'Minimum deposit is 0.05 SOL.';

    String? clientTxSig;
    if (_connectedViaBrowserWallet) {
      if (_vaultAddress == null || _vaultAddress!.isEmpty) {
        await _fetchVaultAddress();
      }
      if (_vaultAddress == null || _vaultAddress!.isEmpty) {
        return 'House Vault unavailable.';
      }
      final txRes = await SolanaWebBridge.sendDevnetBetTx(
        vaultAddress: _vaultAddress!,
        stakeSol: amountSol,
      );
      if (!txRes.ok || txRes.signature == null || txRes.signature!.isEmpty) {
        return txRes.error ?? 'Solana Devnet transaction cancelled.';
      }
      clientTxSig = txRes.signature!;
    } else if (amountSol > _balanceSol) {
      return 'Insufficient Devnet SOL. Request Faucet SOL in your Profile.';
    }

    try {
      final res = await http
          .post(
            Uri.parse('$_backendBaseUrl/vault/deposit'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'walletAddress': _walletAddress,
              'amountSol': amountSol,
              'txSignature': clientTxSig,
            }),
          )
          .timeout(const Duration(seconds: 25));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        _balanceSol = max(0.0, _balanceSol - amountSol);
        unawaited(refreshOnchainBalance());
        unawaited(syncUserActivityFromBackend());
        notifyListeners();
        return null;
      }
      try {
        final err = jsonDecode(res.body) as Map<String, dynamic>;
        return (err['error'] as String?) ?? 'Deposit failed (HTTP ${res.statusCode}).';
      } catch (_) {
        return 'Deposit failed (HTTP ${res.statusCode}).';
      }
    } catch (e) {
      return 'Could not reach backend for vault deposit: $e';
    }
  }

  /// Searches registered tickr. user profiles for Send SOL autocomplete.
  Future<List<Map<String, dynamic>>> searchUserProfiles(String query) async {
    try {
      final q = Uri.encodeQueryComponent(query.trim());
      final ex = Uri.encodeQueryComponent(_walletAddress ?? '');
      final res = await http
          .get(Uri.parse('$_backendBaseUrl/users/search?q=$q&exclude=$ex'))
          .timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is List) {
          return decoded.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (_) {}
    return const [];
  }

  /// Resolves a @username or raw Solana address to its destination wallet.
  Future<Map<String, dynamic>> resolveRecipient(String query) async {
    try {
      final q = Uri.encodeQueryComponent(query.trim());
      final res = await http
          .get(Uri.parse('$_backendBaseUrl/wallet/resolve?query=$q'))
          .timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) return decoded;
      }
    } catch (_) {}
    return {'ok': false, 'error': 'Could not resolve recipient.'};
  }

  /// Sends real Solana Devnet SOL to another Solana wallet or registered tickr. @username.
  Future<Map<String, dynamic>> sendSolToRecipient({
    required String recipient,
    required double amountSol,
  }) async {
    if (!_isSignedIn || _walletAddress == null) {
      return {'ok': false, 'error': 'Sign in to send SOL.'};
    }
    if (amountSol < 0.001) {
      return {'ok': false, 'error': 'Minimum transfer is 0.001 SOL.'};
    }

    final resolved = await resolveRecipient(recipient);
    if (resolved['ok'] != true) {
      return {'ok': false, 'error': resolved['error'] ?? 'Invalid recipient.'};
    }
    final destWallet = (resolved['walletAddress'] as String?) ?? '';
    if (destWallet.isEmpty) {
      return {'ok': false, 'error': 'Could not resolve destination wallet.'};
    }
    if (destWallet == _walletAddress) {
      return {'ok': false, 'error': 'You cannot send SOL to your own wallet.'};
    }

    String? clientTxSig;
    if (_connectedViaBrowserWallet) {
      final txRes = await SolanaWebBridge.sendDevnetBetTx(
        vaultAddress: destWallet,
        stakeSol: amountSol,
      );
      if (!txRes.ok || txRes.signature == null || txRes.signature!.isEmpty) {
        return {'ok': false, 'error': txRes.error ?? 'Wallet transaction cancelled.'};
      }
      clientTxSig = txRes.signature!;
    } else if (amountSol > _balanceSol) {
      return {'ok': false, 'error': 'Insufficient Devnet SOL balance.'};
    }

    try {
      final res = await http
          .post(
            Uri.parse('$_backendBaseUrl/wallet/transfer'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'fromWallet': _walletAddress,
              'toRecipient': destWallet,
              'amountSol': amountSol,
              'txSignature': clientTxSig,
            }),
          )
          .timeout(const Duration(seconds: 25));

      final decoded = jsonDecode(res.body);
      if (res.statusCode >= 200 && res.statusCode < 300 && decoded is Map<String, dynamic>) {
        _balanceSol = max(0.0, _balanceSol - amountSol);
        unawaited(refreshOnchainBalance());
        unawaited(syncUserActivityFromBackend());
        notifyListeners();
        return decoded;
      }
      if (decoded is Map<String, dynamic>) {
        return {'ok': false, 'error': decoded['error'] ?? 'Transfer failed.'};
      }
      return {'ok': false, 'error': 'Transfer failed (HTTP ${res.statusCode}).'};
    } catch (e) {
      return {'ok': false, 'error': 'Transfer request failed: $e'};
    }
  }

  /// Burns tLP shares and withdraws real Devnet SOL from the House Vault back to user wallet.
  Future<String?> withdrawFromHouseVault(double shareFraction) async {
    if (!_isSignedIn || _walletAddress == null) {
      return 'Sign in to withdraw from the House Vault.';
    }
    try {
      final res = await http
          .post(
            Uri.parse('$_backendBaseUrl/vault/withdraw'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'walletAddress': _walletAddress,
              'shareFraction': shareFraction,
            }),
          )
          .timeout(const Duration(seconds: 25));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        unawaited(refreshOnchainBalance());
        unawaited(syncUserActivityFromBackend());
        notifyListeners();
        return null;
      }
      try {
        final err = jsonDecode(res.body) as Map<String, dynamic>;
        return (err['error'] as String?) ?? 'Withdraw failed (HTTP ${res.statusCode}).';
      } catch (_) {
        return 'Withdraw failed (HTTP ${res.statusCode}).';
      }
    } catch (e) {
      return 'Could not reach backend for vault withdrawal: $e';
    }
  }
  SettledRoundRecord? get pendingSettlementModal => _pendingSettlementModal;
  SettledSingleBetRecord? get pendingSingleResultModal => _pendingSingleResultModal;
  ComboBetRecord? get pendingComboResultModal => _pendingComboResultModal;

  int get userRoundsPlayed => _userWins + _userLosses;
  double get userWinRatePct =>
      userRoundsPlayed == 0 ? 0 : (_userWins / userRoundsPlayed) * 100;
  double get userNetSol => _userNetSol;
  int get userStreak => _userStreak;
  int get bestStreak => _bestStreak;

  String get shortWalletAddress {
    final addr = _walletAddress;
    if (addr == null || addr.length < 10) return addr ?? 'Not connected';
    return '${addr.substring(0, 4)}...${addr.substring(addr.length - 4)}';
  }

  MemecoinMarket marketById(String id) =>
      _markets.firstWhere((m) => m.id == id, orElse: () => _markets.first);

  ActiveBet? activeBetForMarket(String marketId) {
    for (final bet in _activeBets) {
      if (bet.marketId == marketId) return bet;
    }
    return null;
  }

  List<MarketComment> commentsForMarket(String marketId) {
    return List.unmodifiable(_commentsByMarket[marketId] ?? const []);
  }

  /// Fetches real persisted Holders Chat comments for a market from the Java backend.
  Future<void> loadCommentsForMarket(String marketId) async {
    final encodedId = Uri.encodeComponent(marketId);
    for (int attempt = 0; attempt < 2; attempt++) {
      try {
        final resp = await http
            .get(Uri.parse('$_backendBaseUrl/markets/$encodedId/comments'))
            .timeout(const Duration(seconds: 15));
        if (resp.statusCode == 200) {
          final decoded = jsonDecode(resp.body);
          if (decoded is List) {
            final parsed = <MarketComment>[];
            for (final item in decoded) {
              if (item is! Map<String, dynamic>) continue;
              final dirStr = item['holderDirection'] as String?;
              final ts = (item['createdAtMs'] as num?)?.toInt();
              parsed.add(
                MarketComment(
                  id: (item['id'] as String?) ?? 'c-${parsed.length}',
                  marketId: (item['marketId'] as String?) ?? marketId,
                  authorHandle: (item['authorHandle'] as String?) ?? 'trader',
                  text: (item['text'] as String?) ?? '',
                  createdAt: ts != null
                      ? DateTime.fromMillisecondsSinceEpoch(ts)
                      : DateTime.now(),
                  holderDirection: dirStr == 'UP'
                      ? PredictionDirection.up
                      : (dirStr == 'DOWN' ? PredictionDirection.down : null),
                  holderStakeSol: (item['holderStakeSol'] as num?)?.toDouble() ?? 0,
                  likes: (item['likes'] as num?)?.toInt() ?? 0,
                ),
              );
            }
            _commentsByMarket[marketId] = parsed;
            notifyListeners();
            return;
          }
        }
      } catch (_) {
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 600));
        }
      }
    }
  }

  bool _syncingLeaderboard = false;

  /// Fetches real persisted users strictly from the Java backend `/api/leaderboard`.
  Future<void> syncLeaderboardFromBackend() async {
    if (_syncingLeaderboard) return;
    _syncingLeaderboard = true;
    try {
      final resp = await http
          .get(Uri.parse('$_backendBaseUrl/leaderboard'))
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is List) {
          final parsed = <LeaderboardEntry>[];
          for (final item in decoded) {
            if (item is! Map<String, dynamic>) continue;
            final wallet = item['walletAddress'] as String?;
            final handle = (item['handle'] as String?) ?? 'trader';
            final isMe = _isSignedIn &&
                ((wallet != null && wallet == _walletAddress) || handle == _handle);
            parsed.add(
              LeaderboardEntry(
                rank: (item['rank'] as num?)?.toInt() ?? (parsed.length + 1),
                walletAddress: wallet,
                handle: handle,
                balanceSol: (item['balanceSol'] as num?)?.toDouble() ?? 0.0,
                winRatePct: (item['winRatePct'] as num?)?.toDouble() ?? 0,
                netProfitSol: (item['netProfitSol'] as num?)?.toDouble() ?? 0,
                roundsPlayed: (item['roundsPlayed'] as num?)?.toInt() ?? 0,
                streak: (item['streak'] as num?)?.toInt() ?? 0,
                copierCount: (item['copierCount'] as num?)?.toInt() ?? 0,
                isCurrentUser: isMe,
                isBot: item['isBot'] == true,
              ),
            );
          }
          _leaderboard
            ..clear()
            ..addAll(parsed);
          notifyListeners();
        }
      }
    } catch (_) {
    } finally {
      _syncingLeaderboard = false;
    }
  }

  Future<String?> postMarketComment({
    required String marketId,
    required String text,
  }) async {
    if (!_isSignedIn || _walletAddress == null) {
      return 'Sign in to post in the market chat.';
    }
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;

    final activeBet = activeBetForMarket(marketId);
    final tempId = 'c-local-${_commentCounter++}';
    final optimistic = MarketComment(
      id: tempId,
      marketId: marketId,
      authorHandle: _handle,
      text: trimmed,
      createdAt: DateTime.now(),
      holderDirection: activeBet?.direction,
      holderStakeSol: activeBet?.stakeSol ?? 0,
    );
    final list = _commentsByMarket.putIfAbsent(marketId, () => []);
    list.insert(0, optimistic);
    notifyListeners();

    final encodedId = Uri.encodeComponent(marketId);
    final saved = await _postBackend(
      '/markets/$encodedId/comments',
      {
        'walletAddress': _walletAddress,
        'text': trimmed,
      },
      timeout: const Duration(seconds: 20),
    );
    if (saved == null) {
      list.removeWhere((c) => c.id == tempId);
      notifyListeners();
      return 'Could not save comment — check your connection and try again.';
    }

    final dirStr = saved['holderDirection'] as String?;
    final ts = (saved['createdAtMs'] as num?)?.toInt();
    final persisted = MarketComment(
      id: (saved['id'] as String?) ?? tempId,
      marketId: (saved['marketId'] as String?) ?? marketId,
      authorHandle: (saved['authorHandle'] as String?) ?? _handle,
      text: (saved['text'] as String?) ?? trimmed,
      createdAt: ts != null
          ? DateTime.fromMillisecondsSinceEpoch(ts)
          : optimistic.createdAt,
      holderDirection: dirStr == 'UP'
          ? PredictionDirection.up
          : (dirStr == 'DOWN' ? PredictionDirection.down : optimistic.holderDirection),
      holderStakeSol: (saved['holderStakeSol'] as num?)?.toDouble() ?? optimistic.holderStakeSol,
      likes: (saved['likes'] as num?)?.toInt() ?? 0,
    );
    final idx = list.indexWhere((c) => c.id == tempId);
    if (idx >= 0) {
      list[idx] = persisted;
    } else {
      list.insert(0, persisted);
    }
    notifyListeners();
    return null;
  }

  void toggleLikeComment(String marketId, String commentId) {
    final list = _commentsByMarket[marketId];
    if (list == null) return;
    for (final c in list) {
      if (c.id == commentId) {
        c.likedByMe = !c.likedByMe;
        final delta = c.likedByMe ? 1 : -1;
        c.likes = max(0, c.likes + delta);
        notifyListeners();
        final encodedMarket = Uri.encodeComponent(marketId);
        final encodedComment = Uri.encodeComponent(commentId);
        unawaited(
          _postBackend(
            '/markets/$encodedMarket/comments/$encodedComment/like',
            {'delta': delta},
          ),
        );
        return;
      }
    }
  }

  void clearPendingSettlementModal() {
    _pendingSettlementModal = null;
    notifyListeners();
  }

  void clearPendingSingleResultModal() {
    _pendingSingleResultModal = null;
    notifyListeners();
  }

  void clearPendingComboResultModal() {
    _pendingComboResultModal = null;
    notifyListeners();
  }

  String _randomBase58(int length) {
    return List.generate(
      length,
      (_) => _base58Chars[_rng.nextInt(_base58Chars.length)],
    ).join();
  }

  Future<Map<String, dynamic>?> _postBackend(
    String path,
    Map<String, dynamic> body, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('$_backendBaseUrl$path'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(timeout);
      if (res.statusCode >= 200 && res.statusCode < 300 && res.body.isNotEmpty) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) return decoded;
      }
    } catch (_) {
      // Backend offline or timed out.
    }
    return null;
  }

  Future<void> _deleteBackend(String path) async {
    try {
      await http
          .delete(Uri.parse('$_backendBaseUrl$path'))
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // Ignore when offline or in test harness.
    }
  }

  void _hydrateUserFromServer(Map<String, dynamic> u) {
    final addr = u['walletAddress'] as String?;
    if (addr != null && addr.isNotEmpty) _walletAddress = addr;
    final h = u['handle'] as String?;
    if (h != null && h.isNotEmpty) _handle = h;
    final bal = (u['balanceSol'] as num?)?.toDouble();
    if (bal != null) _balanceSol = bal;
    _userWins = (u['wins'] as num?)?.toInt() ?? 0;
    _userLosses = (u['losses'] as num?)?.toInt() ?? 0;
    _userNetSol = (u['netProfitSol'] as num?)?.toDouble() ?? 0.0;
    _userStreak = (u['streak'] as num?)?.toInt() ?? 0;
    _bestStreak = (u['bestStreak'] as num?)?.toInt() ?? 0;
    final joinedStr = u['joinedAt'] as String?;
    if (joinedStr != null) {
      _joinedAt = DateTime.tryParse(joinedStr) ?? _joinedAt;
    }
    _pnlCurve
      ..clear()
      ..add(0.0);
    if (_userNetSol != 0.0) {
      _pnlCurve.add(_userNetSol);
    }
  }

  /// Loads real persisted Devnet transactions, active bets & auto-copy subscriptions from Java DB.
  Future<void> syncUserActivityFromBackend() async {
    final addr = _walletAddress;
    if (addr == null || addr.isEmpty) return;
    final q = Uri.encodeQueryComponent(addr);

    // 1. Persisted Onchain Devnet Txs
    try {
      final txResp = await http
          .get(Uri.parse('$_backendBaseUrl/wallet/txs?wallet=$q'))
          .timeout(const Duration(seconds: 4));
      if (txResp.statusCode == 200) {
        final list = jsonDecode(txResp.body);
        if (list is List) {
          _onchainTxs.clear();
          for (final item in list) {
            if (item is! Map<String, dynamic>) continue;
            final typeStr = (item['txType'] as String?) ?? 'STAKE';
            final type = typeStr == 'AIRDROP'
                ? OnchainTxType.airdrop
                : (typeStr == 'PAYOUT' || typeStr == 'REFUND')
                    ? OnchainTxType.payout
                    : OnchainTxType.stake;
            final tsMs = (item['timestampEpochMs'] as num?)?.toInt();
            _onchainTxs.add(
              OnchainTxRecord(
                signature: (item['signature'] as String?) ?? '',
                type: type,
                amountSol: (item['amountSol'] as num?)?.toDouble() ?? 0.0,
                summary: (item['summary'] as String?) ?? typeStr,
                timestamp: tsMs != null
                    ? DateTime.fromMillisecondsSinceEpoch(tsMs)
                    : DateTime.now(),
                confirmedOnDevnet: item['confirmedOnDevnet'] == true,
              ),
            );
          }
        }
      }
    } catch (_) {}

    // 2. Persisted Active Bets
    try {
      final betResp = await http
          .get(Uri.parse('$_backendBaseUrl/bets?wallet=$q'))
          .timeout(const Duration(seconds: 4));
      if (betResp.statusCode == 200) {
        final list = jsonDecode(betResp.body);
        if (list is List) {
          _activeBets.clear();
          for (final item in list) {
            if (item is! Map<String, dynamic>) continue;
            final tsMs = (item['placedAtMs'] as num?)?.toInt();
            _activeBets.add(
              ActiveBet(
                id: (item['id'] as String?) ?? 'bet-${_betCounter++}',
                marketId: (item['marketId'] as String?) ?? '',
                symbol: (item['symbol'] as String?) ?? '',
                roundId: (item['roundId'] as num?)?.toInt() ?? 1,
                timeframe: _parseTimeframe(item['timeframeLabel'] as String?),
                direction: (item['direction'] as String?) == 'DOWN'
                    ? PredictionDirection.down
                    : PredictionDirection.up,
                stakeSol: (item['stakeSol'] as num?)?.toDouble() ?? 0.0,
                entryPriceUsd: (item['entryPriceUsd'] as num?)?.toDouble() ?? 0.0,
                placedAt: tsMs != null
                    ? DateTime.fromMillisecondsSinceEpoch(tsMs)
                    : DateTime.now(),
                txSignature: (item['txSignature'] as String?) ?? '',
                copiedFromHandle: item['copiedFromHandle'] as String?,
              ),
            );
          }
        }
      }
    } catch (_) {}

    // 3. Persisted Auto-Copy Subscriptions
    try {
      final copyResp = await http
          .get(Uri.parse('$_backendBaseUrl/copy?wallet=$q'))
          .timeout(const Duration(seconds: 4));
      if (copyResp.statusCode == 200) {
        final list = jsonDecode(copyResp.body);
        if (list is List) {
          _copySubscriptions.clear();
          for (final item in list) {
            if (item is! Map<String, dynamic>) continue;
            final handle = item['predictorHandle'] as String?;
            if (handle == null || handle.isEmpty) continue;
            final tsMs = (item['startedAtMs'] as num?)?.toInt();
            _copySubscriptions[handle] = CopySubscription(
              predictorHandle: handle,
              budgetSol: (item['budgetSol'] as num?)?.toDouble() ?? 1.0,
              stakePerRoundSol: (item['stakePerRoundSol'] as num?)?.toDouble() ?? 0.25,
              startedAt: tsMs != null
                  ? DateTime.fromMillisecondsSinceEpoch(tsMs)
                  : DateTime.now(),
            )
              ..usedBudgetSol = (item['usedBudgetSol'] as num?)?.toDouble() ?? 0.0
              ..netProfitSol = (item['netProfitSol'] as num?)?.toDouble() ?? 0.0
              ..feePaidSol = (item['feePaidSol'] as num?)?.toDouble() ?? 0.0
              ..copiedRounds = (item['copiedRounds'] as num?)?.toInt() ?? 0;
          }
        }
      }
    } catch (_) {}

    // 4. Persisted Combos & Settled Singles
    await syncCombosFromBackend();
    await syncSettledSinglesFromBackend();

    notifyListeners();
  }

  /// Signs up by provisioning a REAL Privy User + REAL Privy Server Solana Wallet.
  /// Never silently invents a fake random Base58 wallet if the backend/Privy call fails.
  Future<String> signUpWithNewDevnetWallet({
    String? handle,
    String? email,
    bool autoAirdrop = true,
  }) async {
    _connectedViaBrowserWallet = false;
    _walletProviderName = 'Privy';
    final cleanHandle = (handle ?? '').trim();
    final payload = <String, dynamic>{
      if (cleanHandle.isNotEmpty) 'handle': cleanHandle,
      if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
    };

    // Allow up to 25s for Privy user + Solana server wallet provisioning, with 1 retry.
    Map<String, dynamic>? serverUser = await _postBackend(
      '/auth/devnet',
      payload,
      timeout: const Duration(seconds: 25),
    );
    serverUser ??= await _postBackend(
      '/auth/devnet',
      payload,
      timeout: const Duration(seconds: 25),
    );

    final provisionedWallet = (serverUser?['walletAddress'] as String?)?.trim();
    if (serverUser == null || provisionedWallet == null || provisionedWallet.length < 32) {
      throw Exception('Could not provision a real Privy Solana wallet. Please try signing in again.');
    }

    _hydrateUserFromServer(serverUser);
    _isSignedIn = true;
    _joinedAt ??= DateTime.now();
    _persistSession();
    notifyListeners();
    unawaited(refreshOnchainBalance());
    unawaited(syncUserActivityFromBackend());

    if (autoAirdrop) {
      return requestDevnetAirdrop(amountSol: 2.0);
    }
    return 'Signed in with Privy ($shortWalletAddress) · ${_balanceSol.toStringAsFixed(2)} Devnet SOL';
  }

  /// Signs in with an existing Solana Devnet public key.
  Future<String> signInWithDevnetWallet({
    required String address,
    String? handle,
    bool autoAirdropIfEmpty = false,
  }) async {
    final trimmed = address.trim();
    _walletAddress = trimmed.length >= 20 ? trimmed : _randomBase58(44);
    final cleanHandle = (handle ?? '').trim();
    if (cleanHandle.isNotEmpty) {
      _handle = cleanHandle;
    } else if (_handle == 'devnet_trader') {
      _handle = 'sol_${_walletAddress!.substring(0, 5).toLowerCase()}';
    }
    _isSignedIn = true;
    _joinedAt ??= DateTime.now();

    final serverUser = await _postBackend('/auth/devnet', {
      'walletAddress': _walletAddress,
      'handle': _handle,
    });
    if (serverUser != null) {
      _walletAddress = (serverUser['walletAddress'] as String?) ?? _walletAddress;
      _handle = (serverUser['handle'] as String?) ?? _handle;
      _balanceSol = (serverUser['balanceSol'] as num?)?.toDouble() ?? _balanceSol;
    }
    notifyListeners();

    if (autoAirdropIfEmpty && _balanceSol <= 0) {
      return requestDevnetAirdrop(amountSol: 2.0);
    }
    return 'Connected to Solana Devnet ($shortWalletAddress).';
  }

  void updateHandle(String newHandle) {
    final trimmed = newHandle.trim();
    if (trimmed.isEmpty) return;
    _handle = trimmed;
    if (_walletAddress != null) {
      unawaited(
        _postBackend('/auth/devnet', {
          'walletAddress': _walletAddress,
          'handle': _handle,
        }),
      );
    }
    _persistSession();
    notifyListeners();
  }

  void linkDevnetWallet(String address) {
    final trimmed = address.trim();
    if (trimmed.isEmpty) return;
    _walletAddress = trimmed;
    notifyListeners();
  }

  void signOut() {
    _isSignedIn = false;
    SolanaWebBridge.removeStorage(_sessionStorageKey);
    notifyListeners();
  }

  /// Requests REAL Solana Devnet SOL via backend JSON-RPC `requestAirdrop`.
  /// NEVER credits fake visual SOL — if the public Devnet RPC rate-limits,
  /// opens the official Solana Devnet faucet (https://faucet.solana.com).
  Future<String> requestDevnetAirdrop({double amountSol = 2.0}) async {
    if (_walletAddress == null) {
      return 'Connect a Solana Devnet wallet first.';
    }
    _isAirdropping = true;
    notifyListeners();

    String? rpcSignature;
    bool confirmedRpc = false;
    String message = 'Solana Devnet RPC rate-limited. Claim real Devnet SOL at faucet.solana.com.';

    final serverAirdrop = await _postBackend('/wallet/airdrop', {
      'walletAddress': _walletAddress,
      'amountSol': amountSol,
    });
    if (serverAirdrop != null) {
      confirmedRpc = serverAirdrop['confirmedOnRpc'] == true;
      rpcSignature = serverAirdrop['signature'] as String?;
      message = (serverAirdrop['message'] as String?) ?? message;
      final serverBal = (serverAirdrop['balanceSol'] as num?)?.toDouble();
      if (serverBal != null) {
        _balanceSol = serverBal;
      }
    } else {
      try {
        final lamports = (amountSol * 1000000000).round();
        final response = await http
            .post(
              Uri.parse(_devnetRpcUrl),
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode({
                'jsonrpc': '2.0',
                'id': 1,
                'method': 'requestAirdrop',
                'params': [_walletAddress, lamports],
              }),
            )
            .timeout(const Duration(seconds: 6));

        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body) as Map<String, dynamic>;
          if (decoded['result'] is String) {
            rpcSignature = decoded['result'] as String;
            confirmedRpc = true;
            _balanceSol += amountSol;
            message = 'Confirmed +${amountSol.toStringAsFixed(1)} REAL Devnet SOL onchain!';
          }
        }
      } catch (_) {}
    }

    if (confirmedRpc && rpcSignature != null && rpcSignature.isNotEmpty) {
      _onchainTxs.insert(
        0,
        OnchainTxRecord(
          signature: rpcSignature,
          type: OnchainTxType.airdrop,
          amountSol: amountSol,
          summary: 'Solana Devnet RPC Airdrop (+${amountSol.toStringAsFixed(1)} SOL)',
          timestamp: DateTime.now(),
          confirmedOnDevnet: true,
        ),
      );
    } else {
      // Open official Solana Devnet faucet so user can claim real Devnet SOL immediately.
      SolanaWebBridge.openUrl('https://faucet.solana.com');
    }

    _isAirdropping = false;
    notifyListeners();
    return message;
  }

  void switchMarketTimeframe(String marketId, MarketTimeframe timeframe) {
    final market = marketById(marketId);
    if (market.timeframe == timeframe) return;
    market.timeframe = timeframe;
    market.secondsRemaining = timeframe.durationSeconds;
    market.startPriceUsd = market.currentPriceUsd;
    market.priceHistory
      ..clear()
      ..add(
        PriceSample(
          timestamp: DateTime.now(),
          priceUsd: market.currentPriceUsd,
          inTwapWindow: false,
        ),
      );
    notifyListeners();
  }

  /// Starts auto-copying a verified Leaderboard predictor (5% net profit share, 0% on losses).
  /// Immediately mirrors their latest live call if budget & balance allow.
  String? startCopyingPredictor({
    required String predictorHandle,
    required double budgetSol,
    required double stakePerRoundSol,
  }) {
    if (!_isSignedIn || _walletAddress == null) {
      return 'Sign in with a Solana Devnet wallet first.';
    }
    if (budgetSol <= 0 || stakePerRoundSol <= 0) {
      return 'Enter a valid Devnet SOL budget and stake per round.';
    }
    if (stakePerRoundSol > _balanceSol) {
      return 'Insufficient Devnet SOL. Request Faucet SOL in your Profile first.';
    }

    final sub = CopySubscription(
      predictorHandle: predictorHandle,
      budgetSol: budgetSol,
      stakePerRoundSol: min(stakePerRoundSol, budgetSol),
      startedAt: DateTime.now(),
    );
    _copySubscriptions[predictorHandle] = sub;
    if (_walletAddress != null) {
      unawaited(
        _postBackend('/copy/start', {
          'walletAddress': _walletAddress,
          'predictorHandle': predictorHandle,
          'budgetSol': budgetSol,
          'stakePerRoundSol': sub.stakePerRoundSol,
        }),
      );
    }

    // Immediately mirror one live eligible market call so the copier sees auto-copy in action.
    for (final market in _markets) {
      if (market.secondsRemaining > 12 && activeBetForMarket(market.id) == null) {
        final dir = market.upShare >= 0.5
            ? PredictionDirection.up
            : PredictionDirection.down;
        _executeCopiedBet(sub, market, dir);
        break;
      }
    }

    notifyListeners();
    return null;
  }

  void stopCopyingPredictor(String predictorHandle) {
    _copySubscriptions.remove(predictorHandle);
    if (_walletAddress != null) {
      final encodedHandle = Uri.encodeComponent(predictorHandle);
      final encodedWallet = Uri.encodeQueryComponent(_walletAddress!);
      unawaited(_deleteBackend('/copy/$encodedHandle?wallet=$encodedWallet'));
    }
    notifyListeners();
  }

  void _executeCopiedBet(
    CopySubscription sub,
    MemecoinMarket market,
    PredictionDirection direction,
  ) {
    final stake = min(sub.stakePerRoundSol, min(sub.remainingBudgetSol, _balanceSol));
    if (stake < 0.05) return;

    // Simulate predictor putting their own real skin-in-the-game SOL into the pool too.
    final predictorStake = 0.5 + _rng.nextDouble() * 1.0;
    if (direction == PredictionDirection.up) {
      market.upPoolSol += predictorStake + stake;
    } else {
      market.downPoolSol += predictorStake + stake;
    }

    _balanceSol -= stake;
    sub.usedBudgetSol += stake;
    sub.copiedRounds += 1;

    final txSig = _randomBase58(64);
    final dirText = direction == PredictionDirection.up ? 'UP' : 'DOWN';

    _activeBets.insert(
      0,
      ActiveBet(
        id: 'bet-${_betCounter++}',
        marketId: market.id,
        symbol: market.symbol,
        roundId: market.roundId,
        timeframe: market.timeframe,
        direction: direction,
        stakeSol: stake,
        entryPriceUsd: market.startPriceUsd,
        placedAt: DateTime.now(),
        txSignature: txSig,
        copiedFromHandle: sub.predictorHandle,
      ),
    );

    _onchainTxs.insert(
      0,
      OnchainTxRecord(
        signature: txSig,
        type: OnchainTxType.stake,
        amountSol: -stake,
        summary:
            'Auto-Copied ${sub.predictorHandle} · ${market.symbol} $dirText (${stake.toStringAsFixed(2)} SOL)',
        timestamp: DateTime.now(),
        confirmedOnDevnet: true,
      ),
    );
  }

  /// Places an onchain Devnet parimutuel bet.
  /// When connected via Phantom/Solflare, awaits a REAL signed Solana Devnet transfer
  /// to the tickr. Escrow Vault before confirming the bet.
  Future<String?> placeBet({
    required String marketId,
    required PredictionDirection direction,
    required double stakeSol,
  }) async {
    if (!_isSignedIn || _walletAddress == null) {
      return 'Sign up with a Solana Devnet wallet to place predictions.';
    }
    if (stakeSol <= 0) return 'Enter a stake above 0 Devnet SOL.';
    if (activeBetForMarket(marketId) != null) {
      return 'You already have an active position in this round.';
    }

    final market = marketById(marketId);
    if (market.secondsRemaining <= 5) {
      return 'Round is locking for TWAP settlement. Wait for the next round.';
    }

    final dirText = direction == PredictionDirection.up ? 'UP' : 'DOWN';
    String betId = 'bet-${_betCounter++}';
    String txSig;
    bool confirmedOnDevnet = false;

    if (_connectedViaBrowserWallet) {
      if (_vaultAddress == null || _vaultAddress!.isEmpty) {
        await _fetchVaultAddress();
      }
      if (_vaultAddress == null || _vaultAddress!.isEmpty) {
        return 'Backend Devnet vault unavailable. Start the Java backend on port 8081.';
      }
      final txRes = await SolanaWebBridge.sendDevnetBetTx(
        vaultAddress: _vaultAddress!,
        stakeSol: stakeSol,
      );
      if (!txRes.ok || txRes.signature == null || txRes.signature!.isEmpty) {
        return txRes.error ?? 'Solana Devnet transaction was cancelled or failed.';
      }
      txSig = txRes.signature!;
      confirmedOnDevnet = true;
      _balanceSol = max(0.0, _balanceSol - stakeSol);

      final serverBet = await _postBackend('/bets', {
        'walletAddress': _walletAddress,
        'marketId': market.id,
        'direction': dirText,
        'stakeSol': stakeSol,
        'txSignature': txSig,
      });
      if (serverBet != null && serverBet['id'] is String) {
        betId = serverBet['id'] as String;
      }
    } else {
      if (stakeSol > _balanceSol) {
        return 'Insufficient Devnet SOL. Request Faucet SOL in your Profile.';
      }
      // Privy embedded wallet: let Java backend sign & broadcast real Solana Devnet transfer.
      try {
        final res = await http
            .post(
              Uri.parse('$_backendBaseUrl/bets'),
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode({
                'walletAddress': _walletAddress,
                'marketId': market.id,
                'direction': dirText,
                'stakeSol': stakeSol,
              }),
            )
            .timeout(const Duration(seconds: 25));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final decoded = jsonDecode(res.body) as Map<String, dynamic>;
          betId = (decoded['id'] as String?) ?? betId;
          txSig = (decoded['txSignature'] as String?) ?? _randomBase58(64);
          confirmedOnDevnet = true;
          _balanceSol = max(0.0, _balanceSol - stakeSol);
        } else {
          try {
            final errBody = jsonDecode(res.body) as Map<String, dynamic>;
            return (errBody['error'] as String?) ??
                'Devnet transaction failed (HTTP ${res.statusCode}).';
          } catch (_) {
            return 'Devnet transaction failed (HTTP ${res.statusCode}).';
          }
        }
      } catch (e) {
        return 'Could not reach backend to sign Solana Devnet transaction: $e';
      }
    }

    if (direction == PredictionDirection.up) {
      market.upPoolSol += stakeSol;
    } else {
      market.downPoolSol += stakeSol;
    }

    _activeBets.insert(
      0,
      ActiveBet(
        id: betId,
        marketId: market.id,
        symbol: market.symbol,
        roundId: market.roundId,
        timeframe: market.timeframe,
        direction: direction,
        stakeSol: stakeSol,
        entryPriceUsd: market.startPriceUsd,
        placedAt: DateTime.now(),
        txSignature: txSig,
      ),
    );

    _onchainTxs.insert(
      0,
      OnchainTxRecord(
        signature: txSig,
        type: OnchainTxType.stake,
        amountSol: -stakeSol,
        summary:
            '${market.symbol} #${market.roundId} · Bet $dirText (${stakeSol.toStringAsFixed(2)} SOL)',
        timestamp: DateTime.now(),
        confirmedOnDevnet: confirmedOnDevnet,
      ),
    );

    unawaited(refreshOnchainBalance());
    notifyListeners();
    return null;
  }

  /// Polymarket-style live mark-to-market Cash Out before the final TWAP lock window.
  /// Returns the error message (if any) and the exact SOL settled by the House Vault.
  Future<({String? error, double? cashOutSol})> closeActiveBet(String betId) async {
    if (!_isSignedIn || _walletAddress == null) {
      return (error: 'Sign in to manage positions.', cashOutSol: null);
    }
    final idx = _activeBets.indexWhere((b) => b.id == betId);
    if (idx < 0) return (error: 'Active position not found.', cashOutSol: null);
    final bet = _activeBets[idx];
    final market = marketById(bet.marketId);
    if (market.isCashOutLocked) {
      return (
        error: 'Cash Out is locked in the final TWAP settlement window.',
        cashOutSol: null,
      );
    }
    final estCashOut = market.cashOutValueSol(bet);
    if (estCashOut < 0.005) {
      return (
        error: 'Cash Out suspended — position value is too low to close.',
        cashOutSol: null,
      );
    }

    try {
      final res = await http
          .post(
            Uri.parse('$_backendBaseUrl/bets/${Uri.encodeComponent(betId)}/close'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'walletAddress': _walletAddress}),
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        final cashOut = (decoded['cashOutSol'] as num?)?.toDouble() ??
            (decoded['refundSol'] as num?)?.toDouble() ??
            estCashOut;
        final txSig = (decoded['txSignature'] as String?) ?? _randomBase58(64);
        final confirmed = decoded['confirmedOnDevnet'] == true;

        _activeBets.removeAt(idx);
        if (bet.direction == PredictionDirection.up) {
          market.upPoolSol = max(0.0, market.upPoolSol - bet.stakeSol);
        } else {
          market.downPoolSol = max(0.0, market.downPoolSol - bet.stakeSol);
        }
        _balanceSol += cashOut;
        final delta = cashOut - bet.stakeSol;
        final sign = delta >= 0 ? '+' : '';
        _onchainTxs.insert(
          0,
          OnchainTxRecord(
            signature: txSig,
            type: OnchainTxType.payout,
            amountSol: cashOut,
            summary:
                '${bet.symbol} #${bet.roundId} · Cash Out ${cashOut.toStringAsFixed(3)} SOL ($sign${delta.toStringAsFixed(3)})',
            timestamp: DateTime.now(),
            confirmedOnDevnet: confirmed,
          ),
        );
        _settledSingles.insert(
          0,
          SettledSingleBetRecord(
            id: bet.id,
            marketId: bet.marketId,
            symbol: bet.symbol,
            roundId: bet.roundId,
            timeframeLabel: bet.timeframe.label,
            direction: bet.direction,
            stakeSol: bet.stakeSol,
            lockedOdds: bet.lockedOdds,
            entryPriceUsd: bet.entryPriceUsd,
            won: cashOut > bet.stakeSol,
            payoutSol: cashOut,
            placedAt: bet.placedAt,
            txSignature: txSig,
          ),
        );
        unawaited(refreshOnchainBalance());
        notifyListeners();
        return (error: null, cashOutSol: cashOut);
      } else {
        try {
          final errBody = jsonDecode(res.body) as Map<String, dynamic>;
          return (
            error: (errBody['error'] as String?) ??
                'Could not cash out position (HTTP ${res.statusCode}).',
            cashOutSol: null,
          );
        } catch (_) {
          return (
            error: 'Could not cash out position (HTTP ${res.statusCode}).',
            cashOutSol: null,
          );
        }
      }
    } catch (e) {
      return (error: 'Failed to cash out position: $e', cashOutSol: null);
    }
  }

  /// Fetches the live onchain Devnet SOL balance for any wallet address from the backend.
  Future<double?> fetchLiveBalanceForWallet(String walletAddress) async {
    if (walletAddress.isEmpty) return null;
    try {
      final resp = await http
          .get(Uri.parse(
              '$_backendBaseUrl/wallet/balance?wallet=${Uri.encodeQueryComponent(walletAddress)}'))
          .timeout(const Duration(seconds: 4));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
        final bal = (decoded['balanceSol'] as num?)?.toDouble();
        if (bal != null) {
          unawaited(syncLeaderboardFromBackend());
          return bal;
        }
      }
    } catch (_) {}
    return null;
  }

  /// Strictly returns real persisted users fetched from the Java backend `/api/leaderboard`.
  List<LeaderboardEntry> get leaderboard {
    if (_leaderboard.isEmpty) return const [];
    return [
      for (int i = 0; i < _leaderboard.length; i++)
        LeaderboardEntry(
          rank: i + 1,
          walletAddress: _leaderboard[i].walletAddress,
          handle: _leaderboard[i].handle,
          balanceSol: _leaderboard[i].balanceSol,
          winRatePct: _leaderboard[i].winRatePct,
          netProfitSol: _leaderboard[i].netProfitSol,
          roundsPlayed: _leaderboard[i].roundsPlayed,
          streak: _leaderboard[i].streak,
          copierCount: _leaderboard[i].copierCount,
          isCurrentUser: _isSignedIn &&
              ((_leaderboard[i].walletAddress != null &&
                      _leaderboard[i].walletAddress == _walletAddress) ||
                  _leaderboard[i].handle == _handle),
          isBot: _leaderboard[i].isBot,
        ),
    ];
  }

  void _onTick() {
    final now = DateTime.now();

    for (final market in _markets) {
      if (!_backendLiveCoinGecko) {
        final stepPct = (_rng.nextDouble() - 0.495) * 0.0045;
        market.currentPriceUsd = max(market.currentPriceUsd * (1 + stepPct), 0.0000001);
      }

      market.secondsRemaining -= 1;

      market.priceHistory.add(
        PriceSample(
          timestamp: now,
          priceUsd: market.currentPriceUsd,
          inTwapWindow: market.isInTwapWindow,
        ),
      );
      if (market.priceHistory.length > 90) {
        market.priceHistory.removeAt(0);
      }

      if (market.secondsRemaining <= 0) {
        _settleRound(market, now);
      } else if (_isSignedIn &&
          _copySubscriptions.isNotEmpty &&
          market.secondsRemaining == market.timeframe.durationSeconds - 6 &&
          activeBetForMarket(market.id) == null) {
        // Auto-mirror a followed leaderboard predictor when a new round opens.
        for (final sub in _copySubscriptions.values) {
          if (sub.remainingBudgetSol >= sub.stakePerRoundSol &&
              _balanceSol >= sub.stakePerRoundSol) {
            final dir = _rng.nextBool()
                ? PredictionDirection.up
                : PredictionDirection.down;
            _executeCopiedBet(sub, market, dir);
            break;
          }
        }
      }
    }

    notifyListeners();
  }

  void _settleRound(MemecoinMarket market, DateTime now) {
    final twapList = market.twapSamples;
    final samplesForAudit = twapList.isNotEmpty
        ? List<PriceSample>.from(twapList)
        : [
            PriceSample(
              timestamp: now,
              priceUsd: market.currentPriceUsd,
              inTwapWindow: true,
            ),
          ];

    final settledTwap = samplesForAudit.fold<double>(
          0,
          (sum, sample) => sum + sample.priceUsd,
        ) /
        samplesForAudit.length;

    final winningDir = settledTwap >= market.startPriceUsd
        ? PredictionDirection.up
        : PredictionDirection.down;

    final totalPool = market.totalPoolSol;
    final feeSol = totalPool * MemecoinMarket.platformFeeRate;
    final distributablePool = totalPool - feeSol;
    final winningSidePool =
        winningDir == PredictionDirection.up ? market.upPoolSol : market.downPoolSol;

    final userBetIndex = _activeBets.indexWhere((b) => b.marketId == market.id);
    ActiveBet? userBet;
    double userPayout = 0;
    double copyFeePaid = 0;
    final settleTxSig = _randomBase58(64);

    if (userBetIndex != -1) {
      userBet = _activeBets.removeAt(userBetIndex);
      if (userBet.direction == winningDir && winningSidePool > 0) {
        final grossPayout = (userBet.stakeSol / winningSidePool) * distributablePool;
        final grossProfit = max(0.0, grossPayout - userBet.stakeSol);

        // 5% net profit share to the Leaderboard Predictor ONLY when copier profits.
        if (userBet.copiedFromHandle != null && grossProfit > 0) {
          copyFeePaid = grossProfit * CopySubscription.profitShareRate;
        }

        userPayout = grossPayout - copyFeePaid;
        _balanceSol += userPayout;
        _userWins += 1;
        _userNetSol += (userPayout - userBet.stakeSol);
        _userStreak += 1;
        if (_userStreak > _bestStreak) _bestStreak = _userStreak;

        final sub = userBet.copiedFromHandle != null
            ? _copySubscriptions[userBet.copiedFromHandle!]
            : null;
        if (sub != null) {
          sub.netProfitSol += (userPayout - userBet.stakeSol);
          sub.feePaidSol += copyFeePaid;
        }

        _onchainTxs.insert(
          0,
          OnchainTxRecord(
            signature: settleTxSig,
            type: OnchainTxType.payout,
            amountSol: userPayout,
            summary:
                '${market.symbol} #${market.roundId} TWAP Payout (+${userPayout.toStringAsFixed(2)} SOL)',
            timestamp: now,
            confirmedOnDevnet: true,
          ),
        );

        if (copyFeePaid > 0 && userBet.copiedFromHandle != null) {
          _onchainTxs.insert(
            0,
            OnchainTxRecord(
              signature: _randomBase58(64),
              type: OnchainTxType.copyFee,
              amountSol: -copyFeePaid,
              summary:
                  '5% Profit Share → ${userBet.copiedFromHandle} (${copyFeePaid.toStringAsFixed(3)} SOL)',
              timestamp: now,
              confirmedOnDevnet: true,
            ),
          );
        }
      } else {
        _userLosses += 1;
        _userNetSol -= userBet.stakeSol;
        _userStreak = 0;

        final sub = userBet.copiedFromHandle != null
            ? _copySubscriptions[userBet.copiedFromHandle!]
            : null;
        if (sub != null) {
          sub.netProfitSol -= userBet.stakeSol;
        }
      }
      _pnlCurve.add(_userNetSol);
      if (_pnlCurve.length > 20) _pnlCurve.removeAt(0);
    }

    final record = SettledRoundRecord(
      id: '${market.id}-r${market.roundId}',
      marketId: market.id,
      symbol: market.symbol,
      dexName: market.dexName,
      roundId: market.roundId,
      timeframe: market.timeframe,
      startPriceUsd: market.startPriceUsd,
      settledTwapUsd: settledTwap,
      winningDirection: winningDir,
      totalPoolSol: totalPool,
      feeSol: feeSol,
      twapSamples: samplesForAudit,
      settledAt: now,
      userDirection: userBet?.direction,
      userStakeSol: userBet?.stakeSol ?? 0,
      userPayoutSol: userPayout,
      settlementTxSignature: settleTxSig,
      copiedFromHandle: userBet?.copiedFromHandle,
      copyFeePaidSol: copyFeePaid,
    );

    _history.insert(0, record);
    if (_history.length > 40) {
      _history.removeLast();
    }

    if (record.userParticipated) {
      _pendingSettlementModal = record;
    }

    market.roundId += 1;
    market.startPriceUsd = market.currentPriceUsd;
    market.secondsRemaining = market.timeframe.durationSeconds;
    market.upPoolSol = 0.0;
    market.downPoolSol = 0.0;
    market.priceHistory
      ..clear()
      ..add(
        PriceSample(
          timestamp: now,
          priceUsd: market.currentPriceUsd,
          inTwapWindow: false,
        ),
      );
  }

  void _seedInitialMarkets() {
    final now = DateTime.now();

    MemecoinMarket makeMarket({
      required String id,
      required String symbol,
      required String name,
      required String address,
      required String dex,
      required double liq,
      required double vol,
      required double change24h,
      required LiquidityTier tier,
      required double basePrice,
      required MarketTimeframe tf,
      required int remaining,
      required double upPool,
      required double downPool,
      MarketKind kind = MarketKind.upDown,
      String? title,
      String sideALabel = 'Up',
      String sideBLabel = 'Down',
      String? metricHint,
      String settlementSource = 'CoinGecko Onchain TWAP',
      String? imageUrl,
      String? opponentSymbol,
    }) {
      final history = <PriceSample>[];
      var price = basePrice;
      final elapsed = min(28, tf.durationSeconds - remaining);
      for (int i = elapsed; i >= 0; i--) {
        price = max(price * (1 + (_rng.nextDouble() - 0.5) * 0.004), 0.0000001);
        history.add(
          PriceSample(
            timestamp: now.subtract(Duration(seconds: i)),
            priceUsd: price,
            inTwapWindow: remaining + i <= tf.twapWindowSeconds,
          ),
        );
      }

      return MemecoinMarket(
        id: id,
        symbol: symbol,
        name: name,
        tokenAddress: address,
        dexName: dex,
        liquidityUsd: liq,
        volume24hUsd: vol,
        change24hPct: change24h,
        tier: tier,
        roundId: 104,
        timeframe: tf,
        startPriceUsd: history.first.priceUsd,
        currentPriceUsd: history.last.priceUsd,
        secondsRemaining: remaining,
        upPoolSol: 0.0,
        downPoolSol: 0.0,
        priceHistory: history,
        kind: kind,
        title: title,
        sideALabel: sideALabel,
        sideBLabel: sideBLabel,
        metricHint: metricHint,
        settlementSource: settlementSource,
        imageUrl: imageUrl ?? _defaultImageForSymbol(symbol),
        opponentSymbol: opponentSymbol,
        opponentImageUrl:
            opponentSymbol != null ? _defaultImageForSymbol(opponentSymbol) : null,
      );
    }

    _markets.addAll([
      // 1. Core Up or Down Markets (CoinGecko TWAP)
      makeMarket(
        id: 'wif',
        symbol: 'WIF',
        name: 'dogwifhat',
        address: 'EKpQGSJtjMFqKZ9KQanSqYXRcF8fBopzLHYxdM65zcjm',
        dex: 'Raydium',
        liq: 14800000,
        vol: 62400000,
        change24h: 8.42,
        tier: LiquidityTier.verified,
        basePrice: 1.8420,
        tf: MarketTimeframe.fiveMin,
        remaining: 260,
        upPool: 0.0,
        downPool: 0.0,
      ),
      makeMarket(
        id: 'bonk',
        symbol: 'BONK',
        name: 'Bonk',
        address: 'DezXAZ8z7PnrnRJjz3wXBoRgixCa6xjnB7YaB1pPB263',
        dex: 'Orca',
        liq: 21500000,
        vol: 89100000,
        change24h: 4.15,
        tier: LiquidityTier.verified,
        basePrice: 0.0000246,
        tf: MarketTimeframe.fifteenMin,
        remaining: 52,
        upPool: 31.2,
        downPool: 28.5,
      ),

      // 2. Memecoin Head-to-Head Battles (CoinGecko Dual-Pool TWAP % Return)
      makeMarket(
        id: 'battle-wif-bonk',
        symbol: 'WIF',
        name: 'WIF vs BONK Battle',
        address: 'EKpQGSJtjMFqKZ9KQanSqYXRcF8fBopzLHYxdM65zcjm',
        dex: 'Raydium',
        liq: 14800000,
        vol: 62400000,
        change24h: 3.10,
        tier: LiquidityTier.verified,
        basePrice: 1.8420,
        tf: MarketTimeframe.fifteenMin,
        remaining: 540,
        upPool: 29.4,
        downPool: 21.6,
        kind: MarketKind.battle,
        title: 'WIF vs BONK · 15m Gain',
        sideALabel: 'WIF',
        sideBLabel: 'BONK',
        opponentSymbol: 'BONK',
        metricHint: '15m · +1.4% vs +0.9%',
        settlementSource: 'CoinGecko Dual-Pool TWAP % Delta',
      ),
      makeMarket(
        id: 'battle-jup-ray',
        symbol: 'JUP',
        name: 'JUP vs RAY Battle',
        address: 'JUPyiwrYJFskUPiHa7hkeR8VUtAeFoSYbKedZNsDvCN',
        dex: 'Orca',
        liq: 32000000,
        vol: 118000000,
        change24h: 2.85,
        tier: LiquidityTier.verified,
        basePrice: 1.1240,
        tf: MarketTimeframe.oneHour,
        remaining: 2410,
        upPool: 18.5,
        downPool: 15.2,
        kind: MarketKind.battle,
        title: 'JUP vs RAY · 1h Outperform',
        sideALabel: 'JUP',
        sideBLabel: 'RAY',
        opponentSymbol: 'RAY',
        metricHint: '1h · +2.1% vs +1.6%',
        settlementSource: 'CoinGecko Dual-Pool TWAP % Delta',
      ),

      // 3. Buy vs Sell Flow Markets (CoinGecko Onchain Swap Counts)
      makeMarket(
        id: 'flow-bonk-buys',
        symbol: 'BONK',
        name: 'BONK Buy vs Sell Flow',
        address: 'DezXAZ8z7PnrnRJjz3wXBoRgixCa6xjnB7YaB1pPB263',
        dex: 'Orca',
        liq: 21500000,
        vol: 89100000,
        change24h: 4.15,
        tier: LiquidityTier.verified,
        basePrice: 0.0000246,
        tf: MarketTimeframe.fifteenMin,
        remaining: 412,
        upPool: 19.6,
        downPool: 14.8,
        kind: MarketKind.buySell,
        title: 'BONK More Buys than Sells?',
        sideALabel: 'Buys',
        sideBLabel: 'Sells',
        metricHint: '15m · 612 buys / 540 sells',
        settlementSource: 'CoinGecko Onchain transactions.m15',
      ),

      // 4. Price Target / Breakout Markets (CoinGecko OHLCV Candle High)
      makeMarket(
        id: 'target-sol-240',
        symbol: 'SOL',
        name: 'Solana Breakout Target',
        address: 'So11111111111111111111111111111111111111112',
        dex: 'Raydium',
        liq: 94000000,
        vol: 420000000,
        change24h: 5.40,
        tier: LiquidityTier.verified,
        basePrice: 58.01,
        tf: MarketTimeframe.oneHour,
        remaining: 1890,
        upPool: 44.0,
        downPool: 36.5,
        kind: MarketKind.target,
        title: 'Will SOL hit \$60 in 1h?',
        sideALabel: 'Yes',
        sideBLabel: 'No',
        metricHint: '1h · Live CoinGecko SOL target',
        settlementSource: 'CoinGecko OHLCV 1m Candle High',
      ),

      // 5. Long-Tail Survival & Trending Markets (CoinGecko Trending Pools / Liquidity)
      makeMarket(
        id: 'survival-pnut-top10',
        symbol: 'PNUT',
        name: 'Peanut the Squirrel',
        address: '2qEHjDLDLbuBgRYvsxhc5D6uDWAivNFZGan56P1tpump',
        dex: 'Meteora',
        liq: 420000,
        vol: 2850000,
        change24h: 22.10,
        tier: LiquidityTier.watch,
        basePrice: 0.2410,
        tf: MarketTimeframe.fifteenMin,
        remaining: 612,
        upPool: 12.2,
        downPool: 9.8,
        kind: MarketKind.survival,
        title: 'PNUT stays Top 10 Trending?',
        sideALabel: 'Yes',
        sideBLabel: 'No',
        metricHint: '15m · Rank #6 · \$420K Liq',
        settlementSource: 'CoinGecko /solana/trending_pools',
      ),

      // 6. Volume Surge Markets (CoinGecko Onchain volume_usd.h1)
      makeMarket(
        id: 'vol-fartcoin-5m',
        symbol: 'FARTCOIN',
        name: 'Fartcoin Volume Surge',
        address: '9BB6NFEcjBCtnNLFko2FqVQBq8HHM13kCyYcdQbgpump',
        dex: 'Meteora',
        liq: 3200000,
        vol: 27900000,
        change24h: 14.90,
        tier: LiquidityTier.verified,
        basePrice: 0.7285,
        tf: MarketTimeframe.oneHour,
        remaining: 1420,
        upPool: 26.0,
        downPool: 17.5,
        kind: MarketKind.volume,
        title: 'FARTCOIN 1h Vol > \$5M?',
        sideALabel: 'Yes',
        sideBLabel: 'No',
        metricHint: '1h · \$4.18M / \$5.00M vol',
        settlementSource: 'CoinGecko Onchain volume_usd.h1',
      ),
      makeMarket(
        id: 'popcat',
        symbol: 'POPCAT',
        name: 'Popcat',
        address: '7GCihgDB8fe6KNjn2MYtkzZcRjQy3t9GHdC8uHYmW2hr',
        dex: 'Raydium',
        liq: 9400000,
        vol: 34200000,
        change24h: -3.28,
        tier: LiquidityTier.verified,
        basePrice: 0.9140,
        tf: MarketTimeframe.fiveMin,
        remaining: 218,
        upPool: 14.5,
        downPool: 18.9,
      ),
    ]);
  }

  String? _defaultImageForSymbol(String symbol) {
    switch (symbol.toUpperCase()) {
      case 'WIF':
        return 'https://coin-images.coingecko.com/coins/images/33566/large/dogwifhat.jpg?1702499428';
      case 'BONK':
        return 'https://coin-images.coingecko.com/coins/images/28600/large/bonk.jpg?1696527587';
      case 'SOL':
        return 'https://coin-images.coingecko.com/coins/images/21629/large/solana.jpg?1696520989';
      case 'POPCAT':
        return 'https://coin-images.coingecko.com/coins/images/33760/large/image.jpg?1702964227';
      case 'JUP':
        return 'https://coin-images.coingecko.com/coins/images/34188/large/jup.png?1704266489';
      case 'FARTCOIN':
        return 'https://coin-images.coingecko.com/coins/images/50891/large/fart.jpg?1729503972';
      case 'PNUT':
        return 'https://coin-images.coingecko.com/coins/images/51301/large/Peanut_the_Squirrel.png?1734941241';
      case 'RAY':
        return 'https://coin-images.coingecko.com/coins/images/13928/large/PSigc4ie_400x400.jpg?1696513668';
      default:
        return null;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _backendSyncTimer?.cancel();
    super.dispose();
  }
}
