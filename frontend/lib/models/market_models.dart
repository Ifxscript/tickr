enum PredictionDirection { up, down }

enum MarketKind {
  upDown('Up/Down'),
  battle('Battles'),
  buySell('Flow'),
  target('Targets'),
  survival('Top 10'),
  volume('Volume');

  const MarketKind(this.categoryLabel);
  final String categoryLabel;
}

enum MarketTimeframe {
  oneMin('1m', 60, 15),
  fiveMin('5m', 300, 30),
  fifteenMin('15m', 900, 60),
  oneHour('1h', 3600, 120),
  oneDay('24h', 86400, 300),
  oneWeek('7d', 604800, 900),
  oneMonth('30d', 2592000, 1800);

  const MarketTimeframe(this.label, this.durationSeconds, this.twapWindowSeconds);

  final String label;
  final int durationSeconds;
  final int twapWindowSeconds;
}

enum LiquidityTier {
  verified('Verified'),
  watch('Watch');

  const LiquidityTier(this.label);
  final String label;
}

class PriceSample {
  const PriceSample({
    required this.timestamp,
    required this.priceUsd,
    required this.inTwapWindow,
  });

  final DateTime timestamp;
  final double priceUsd;
  final bool inTwapWindow;
}

class MemecoinMarket {
  MemecoinMarket({
    required this.id,
    required this.symbol,
    required this.name,
    required this.tokenAddress,
    required this.dexName,
    required this.liquidityUsd,
    required this.volume24hUsd,
    required this.change24hPct,
    required this.tier,
    required this.roundId,
    required this.timeframe,
    required this.startPriceUsd,
    required this.currentPriceUsd,
    required this.secondsRemaining,
    required this.upPoolSol,
    required this.downPoolSol,
    this.sideAOdds = 1.91,
    this.sideBOdds = 1.91,
    this.fairProbA = 0.5,
    required this.priceHistory,
    this.kind = MarketKind.upDown,
    this.title,
    this.sideALabel = 'Up',
    this.sideBLabel = 'Down',
    this.metricHint,
    this.settlementSource = 'CoinGecko Onchain TWAP',
    this.imageUrl,
    this.opponentSymbol,
    this.opponentImageUrl,
    this.targetPriceUsd = 0,
    this.volume1hUsd = 0,
    this.volumeTargetUsd = 0,
    this.buys15m = 0,
    this.sells15m = 0,
    this.trendingRank = 0,
    this.marketCapUsd = 0,
    this.totalSupply = 0,
    this.circulatingSupply = 0,
    this.lockedSupply = 0,
    this.launchedAt,
    this.launchPlatform,
  });

  final String id;
  final String symbol;
  final String name;
  final String tokenAddress;
  final String dexName;
  double liquidityUsd;
  double volume24hUsd;
  double change24hPct;
  LiquidityTier tier;
  final MarketKind kind;
  String? title;
  final String sideALabel;
  final String sideBLabel;
  final String? metricHint;
  final String settlementSource;
  String? imageUrl;
  final String? opponentSymbol;
  String? opponentImageUrl;
  double targetPriceUsd;
  double volume1hUsd;
  double volumeTargetUsd;
  int buys15m;
  int sells15m;
  int trendingRank;
  double marketCapUsd;
  double totalSupply;
  double circulatingSupply;
  double lockedSupply;
  String? launchedAt;
  String? launchPlatform;

  String get displayTitle => title ?? '$symbol Up or Down';

  String get gaugeSubtitle => kind == MarketKind.upDown
      ? 'Up'
      : kind == MarketKind.battle
          ? sideALabel
          : kind == MarketKind.buySell
              ? 'Buys'
              : 'Yes';

  int roundId;
  MarketTimeframe timeframe;
  double startPriceUsd;
  double currentPriceUsd;
  int secondsRemaining;
  double upPoolSol;
  double downPoolSol;
  double sideAOdds;
  double sideBOdds;
  double fairProbA;
  final List<PriceSample> priceHistory;

  static const double platformFeeRate = 0.02;

  double get totalPoolSol => upPoolSol + downPoolSol;

  /// Implied probability derived directly from strategic fixed odds.
  double get upShare {
    if (sideAOdds > 1.0 && sideBOdds > 1.0) {
      final invA = 1.0 / sideAOdds;
      final invB = 1.0 / sideBOdds;
      return (invA / (invA + invB)).clamp(0.05, 0.95);
    }
    return totalPoolSol <= 0 ? 0.5 : (upPoolSol / totalPoolSol).clamp(0.05, 0.95);
  }

  double get downShare => 1.0 - upShare;

  static const double lockedSideMaxOdds = 1.08;

  double multiplierFor(PredictionDirection direction) {
    return direction == PredictionDirection.up
        ? (sideAOdds > 1.0 ? sideAOdds : 1.91)
        : (sideBOdds > 1.0 ? sideBOdds : 1.91);
  }

  /// Mirrors backend OddsEngine.isSideLocked: blocks obvious heavy-favorite sides
  /// (e.g. #1-#3 staying Top 10 on 24h/7d, #40-#100 staying outside Top 10 on 24h,
  /// or any side priced <= 1.08x).
  bool isSideLocked(PredictionDirection direction) {
    if (kind == MarketKind.survival && timeframe.durationSeconds >= 86400) {
      if (direction == PredictionDirection.up &&
          trendingRank >= 1 &&
          trendingRank <= 10) {
        if (timeframe.durationSeconds <= 86400 &&
            (trendingRank <= 5 || marketCapUsd >= 90000000)) {
          return true;
        }
        if (timeframe.durationSeconds <= 604800 &&
            (trendingRank <= 3 || marketCapUsd >= 180000000)) {
          return true;
        }
      }
      if (direction == PredictionDirection.down) {
        if (timeframe.durationSeconds <= 86400 && trendingRank >= 18) {
          return true;
        }
        if (timeframe.durationSeconds <= 604800 && trendingRank >= 30) {
          return true;
        }
      }
    }
    if (kind == MarketKind.target &&
        direction == PredictionDirection.up &&
        targetPriceUsd > 0 &&
        currentPriceUsd >= targetPriceUsd) {
      return true;
    }
    if (kind == MarketKind.volume &&
        direction == PredictionDirection.up &&
        volumeTargetUsd > 0 &&
        volume1hUsd >= volumeTargetUsd) {
      return true;
    }
    return multiplierFor(direction) <= lockedSideMaxOdds;
  }

  double estimatedPayout(PredictionDirection direction, double stakeSol) {
    return stakeSol * multiplierFor(direction);
  }

  double get deltaPct =>
      startPriceUsd == 0 ? 0 : ((currentPriceUsd - startPriceUsd) / startPriceUsd) * 100;

  bool get isInTwapWindow => secondsRemaining <= timeframe.twapWindowSeconds;

  int get cashOutLockCutoffSeconds =>
      timeframe.twapWindowSeconds < 15 ? 15 : timeframe.twapWindowSeconds;

  bool get isCashOutLocked => secondsRemaining <= cashOutLockCutoffSeconds;

  /// Live win probability (0..1) for [direction], preferring backend's exact fairProbA.
  double liveWinProbFor(PredictionDirection direction) {
    final pA = (fairProbA > 0.0 && fairProbA < 1.0)
        ? fairProbA
        : upShare;
    return direction == PredictionDirection.up ? pA : (1.0 - pA);
  }

  /// Mirrors backend OddsEngine.computeCashOutSol (Polymarket / Stake-style mark-to-market).
  /// Returns 0.0 when Cash Out is locked (TWAP window) or suspended (position virtually dead).
  double cashOutValueSol(ActiveBet bet) {
    if (bet.stakeSol <= 0 || isCashOutLocked) return 0.0;
    final pWinNow = liveWinProbFor(bet.direction);
    if (pWinNow < 0.04) return 0.0;
    final potentialPayout = bet.stakeSol * bet.lockedOdds;
    const cashOutSpread = 0.065; // 6.5% House Vault margin
    final raw = potentialPayout * pWinNow * (1.0 - cashOutSpread);
    final capped = raw < (potentialPayout * 0.90) ? raw : (potentialPayout * 0.90);
    final rounded = (capped * 10000.0).floorToDouble() / 10000.0;
    return rounded >= 0.005 ? rounded : 0.0;
  }

  List<PriceSample> get twapSamples =>
      priceHistory.where((sample) => sample.inTwapWindow).toList();
}

class ActiveBet {
  const ActiveBet({
    required this.id,
    required this.marketId,
    required this.symbol,
    required this.roundId,
    required this.timeframe,
    required this.direction,
    required this.stakeSol,
    this.lockedOdds = 1.91,
    required this.entryPriceUsd,
    required this.placedAt,
    required this.txSignature,
    this.copiedFromHandle,
  });

  final String id;
  final String marketId;
  final String symbol;
  final int roundId;
  final MarketTimeframe timeframe;
  final PredictionDirection direction;
  final double stakeSol;
  final double lockedOdds;
  final double entryPriceUsd;
  final DateTime placedAt;
  final String txSignature;
  final String? copiedFromHandle;
}

class SettledSingleBetRecord {
  const SettledSingleBetRecord({
    required this.id,
    required this.marketId,
    required this.symbol,
    required this.roundId,
    required this.timeframeLabel,
    required this.direction,
    required this.stakeSol,
    required this.lockedOdds,
    required this.entryPriceUsd,
    required this.won,
    required this.payoutSol,
    required this.placedAt,
    required this.txSignature,
  });

  final String id;
  final String marketId;
  final String symbol;
  final int roundId;
  final String timeframeLabel;
  final PredictionDirection direction;
  final double stakeSol;
  final double lockedOdds;
  final double entryPriceUsd;
  final bool won;
  final double payoutSol;
  final DateTime placedAt;
  final String txSignature;

  double get netDeltaSol => payoutSol - stakeSol;
}

class ComboSlipLeg {
  const ComboSlipLeg({
    required this.marketId,
    required this.symbol,
    required this.title,
    required this.timeframeLabel,
    required this.direction,
    required this.sideLabel,
    required this.lockedOdds,
  });

  final String marketId;
  final String symbol;
  final String title;
  final String timeframeLabel;
  final PredictionDirection direction;
  final String sideLabel;
  final double lockedOdds;
}

class ComboLegRecord {
  const ComboLegRecord({
    required this.marketId,
    required this.symbol,
    required this.title,
    required this.roundId,
    required this.timeframeLabel,
    required this.direction,
    required this.sideLabel,
    required this.lockedOdds,
    required this.status,
  });

  final String marketId;
  final String symbol;
  final String title;
  final int roundId;
  final String timeframeLabel;
  final PredictionDirection direction;
  final String sideLabel;
  final double lockedOdds;
  final String status; // PENDING, WON, LOST
}

class ComboBetRecord {
  const ComboBetRecord({
    required this.id,
    required this.stakeSol,
    required this.totalOdds,
    required this.potentialPayoutSol,
    required this.status,
    required this.placedAt,
    required this.txSignature,
    this.payoutTxSignature,
    required this.legs,
  });

  final String id;
  final double stakeSol;
  final double totalOdds;
  final double potentialPayoutSol;
  final String status; // OPEN, WON, LOST
  final DateTime placedAt;
  final String txSignature;
  final String? payoutTxSignature;
  final List<ComboLegRecord> legs;
}

class CopySubscription {
  CopySubscription({
    required this.predictorHandle,
    required this.budgetSol,
    required this.stakePerRoundSol,
    required this.startedAt,
    this.usedBudgetSol = 0,
    this.netProfitSol = 0,
    this.feePaidSol = 0,
    this.copiedRounds = 0,
  });

  static const double profitShareRate = 0.05;

  final String predictorHandle;
  final double budgetSol;
  final double stakePerRoundSol;
  final DateTime startedAt;
  double usedBudgetSol;
  double netProfitSol;
  double feePaidSol;
  int copiedRounds;

  double get remainingBudgetSol => (budgetSol - usedBudgetSol).clamp(0, budgetSol);
}

enum OnchainTxType {
  airdrop('Devnet Airdrop'),
  stake('Prediction Stake'),
  payout('TWAP Payout'),
  copyFee('5% Copy Profit Share');

  const OnchainTxType(this.label);
  final String label;
}

class OnchainTxRecord {
  const OnchainTxRecord({
    required this.signature,
    required this.type,
    required this.amountSol,
    required this.summary,
    required this.timestamp,
    required this.confirmedOnDevnet,
  });

  final String signature;
  final OnchainTxType type;
  final double amountSol;
  final String summary;
  final DateTime timestamp;
  final bool confirmedOnDevnet;
}

class SettledRoundRecord {
  const SettledRoundRecord({
    required this.id,
    required this.marketId,
    required this.symbol,
    required this.dexName,
    required this.roundId,
    required this.timeframe,
    required this.startPriceUsd,
    required this.settledTwapUsd,
    required this.winningDirection,
    required this.totalPoolSol,
    required this.feeSol,
    required this.twapSamples,
    required this.settledAt,
    this.userDirection,
    this.userStakeSol = 0,
    this.userPayoutSol = 0,
    this.settlementTxSignature = '',
    this.copiedFromHandle,
    this.copyFeePaidSol = 0,
  });

  final String id;
  final String marketId;
  final String symbol;
  final String dexName;
  final int roundId;
  final MarketTimeframe timeframe;
  final double startPriceUsd;
  final double settledTwapUsd;
  final PredictionDirection winningDirection;
  final double totalPoolSol;
  final double feeSol;
  final List<PriceSample> twapSamples;
  final DateTime settledAt;

  final PredictionDirection? userDirection;
  final double userStakeSol;
  final double userPayoutSol;
  final String settlementTxSignature;
  final String? copiedFromHandle;
  final double copyFeePaidSol;

  bool get userParticipated => userDirection != null && userStakeSol > 0;
  bool get userWon => userParticipated && userDirection == winningDirection;
  double get userNetSol => userPayoutSol - userStakeSol;
  double get priceChangePct =>
      startPriceUsd == 0 ? 0 : ((settledTwapUsd - startPriceUsd) / startPriceUsd) * 100;
}

class LeaderboardEntry {
  const LeaderboardEntry({
    required this.rank,
    required this.handle,
    required this.winRatePct,
    required this.netProfitSol,
    required this.roundsPlayed,
    required this.streak,
    this.walletAddress,
    this.balanceSol = 0.0,
    this.copierCount = 0,
    this.isCurrentUser = false,
    this.isBot = false,
  });

  final int rank;
  final String? walletAddress;
  final String handle;
  final double balanceSol;
  final double winRatePct;
  final double netProfitSol;
  final int roundsPlayed;
  final int streak;
  final int copierCount;
  final bool isCurrentUser;
  final bool isBot;
}

class MarketComment {
  MarketComment({
    required this.id,
    required this.marketId,
    required this.authorHandle,
    required this.text,
    required this.createdAt,
    this.holderDirection,
    this.holderStakeSol = 0,
    this.likes = 0,
    this.likedByMe = false,
  });

  final String id;
  final String marketId;
  final String authorHandle;
  final String text;
  final DateTime createdAt;
  final PredictionDirection? holderDirection;
  final double holderStakeSol;
  int likes;
  bool likedByMe;

  bool get isHolder => holderDirection != null && holderStakeSol > 0;
}

String formatPriceUsd(double price) {
  if (price >= 1.0) return '\$${price.toStringAsFixed(4)}';
  if (price >= 0.01) return '\$${price.toStringAsFixed(5)}';
  return '\$${price.toStringAsFixed(7)}';
}

String formatCompactUsd(double value) {
  if (value >= 1e9) return '\$${(value / 1e9).toStringAsFixed(2)}B';
  if (value >= 1e6) return '\$${(value / 1e6).toStringAsFixed(2)}M';
  if (value >= 1e3) return '\$${(value / 1e3).toStringAsFixed(0)}K';
  return '\$${value.toStringAsFixed(0)}';
}

String formatCompactNumber(double value) {
  if (value >= 1e12) return '${(value / 1e12).toStringAsFixed(2)}T';
  if (value >= 1e9) return '${(value / 1e9).toStringAsFixed(2)}B';
  if (value >= 1e6) return '${(value / 1e6).toStringAsFixed(2)}M';
  if (value >= 1e3) return '${(value / 1e3).toStringAsFixed(1)}K';
  return value.toStringAsFixed(0);
}

String formatCountdown(int totalSeconds) {
  final clamped = totalSeconds < 0 ? 0 : totalSeconds;
  if (clamped >= 86400) {
    final days = clamped ~/ 86400;
    final remHours = (clamped % 86400) ~/ 3600;
    return '${days}d ${remHours}h';
  }
  final hours = clamped ~/ 3600;
  final minutes = (clamped % 3600) ~/ 60;
  final seconds = clamped % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    return '${hours.toString().padLeft(2, '0')}:$mm:$ss';
  }
  return '$mm:$ss';
}
