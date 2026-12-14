package com.tickr.service;

import com.tickr.model.TickrModels.*;

/**
 * Strategic Fixed-Odds Pricing Engine for tickr. (User Funds vs. Company House Vault).
 *
 * Computes real-time implied probabilities from live CoinGecko / Solana DEX signals
 * and applies a clean ~4.5% overround (house margin = 0.955) silently baked into the odds.
 */
public final class OddsEngine {
    private static final double PAYOUT_EFFICIENCY = 0.955; // ~4.5% house overround (like Bet9ja/Stake)
    private static final double MIN_ODDS = 1.05;
    private static final double MAX_ODDS = 10.0;
    public static final double LOCKED_SIDE_MAX_ODDS = 1.08;

    private OddsEngine() {}

    public record OddsPair(double sideAOdds, double sideBOdds, double impliedProbA) {}

    /**
     * Returns true when a side is an obvious heavy favorite (e.g. #1-#3 staying Top 10
     * or any side priced <= 1.08x) and must be locked to protect the House Vault.
     */
    public static boolean isSideLocked(MarketState m, Direction dir) {
        if (m.kind == MarketKind.SURVIVAL) {
            // #1-#3 staying in Top 10 is an obvious lock on 24h/7d -> block YES, allow upset NO.
            if (dir == Direction.UP && m.trendingRank >= 1 && m.trendingRank <= 3 && m.durationSeconds <= 604_800) {
                return true;
            }
            // #40-#100 NOT breaking into Top 10 in 24h is an obvious lock -> block NO, allow upset YES.
            if (dir == Direction.DOWN && m.trendingRank >= 40 && m.durationSeconds <= 86_400) {
                return true;
            }
        }
        OddsPair op = computeOdds(m);
        double odds = dir == Direction.UP ? op.sideAOdds() : op.sideBOdds();
        return odds <= LOCKED_SIDE_MAX_ODDS;
    }

    /**
     * Global Per-Round Net Liability Cap (wallet-agnostic Sybil & whale-manipulation defense).
     * Scaled directly to CoinGecko's live DEX pool liquidityUsd so manipulating a thin pool
     * always costs more in DEX fees/slippage than the maximum extractable payout on tickr.
     */
    public static double computeMaxRoundLiabilitySol(MarketState m) {
        double liq = m.liquidityUsd;
        if (liq >= 2_000_000) return 10.0;
        if (liq >= 500_000) return 3.0;
        if (liq >= 100_000) return 1.0;
        return 0.35;
    }

    public static OddsPair computeOdds(MarketState m) {
        double probA = switch (m.kind) {
            case UP_DOWN -> computeUpDownProb(m);
            case BATTLE -> computeBattleProb(m);
            case BUY_SELL -> computeFlowProb(m);
            case TARGET -> computeTargetProb(m);
            case VOLUME -> computeVolumeProb(m);
            case SURVIVAL -> computeSurvivalProb(m);
        };

        // Dynamic Odds Shading: as real SOL piles onto one side across any number of wallets,
        // automatically shorten that side's odds and lengthen the opposite side's odds.
        double capSol = computeMaxRoundLiabilitySol(m);
        double imbalanceSol = m.upPoolSol - m.downPoolSol;
        double shade = clamp(imbalanceSol / Math.max(capSol, 0.25), -1.0, 1.0) * 0.22;
        probA = clamp(probA + shade, 0.06, 0.91);
        double probB = 1.0 - probA;

        double oddsA = round2(clamp(PAYOUT_EFFICIENCY / probA, MIN_ODDS, MAX_ODDS));
        double oddsB = round2(clamp(PAYOUT_EFFICIENCY / probB, MIN_ODDS, MAX_ODDS));
        return new OddsPair(oddsA, oddsB, probA);
    }

    /**
     * 5m / 15m Up or Down: starts at 50/50 (1.91x / 1.91x) and shifts smoothly with
     * live price delta vs. entry price weighted by elapsed time in the round.
     */
    private static double computeUpDownProb(MarketState m) {
        if (m.startPriceUsd <= 0 || m.currentPriceUsd <= 0) return 0.50;
        double deltaPct = ((m.currentPriceUsd - m.startPriceUsd) / m.startPriceUsd) * 100.0;
        double dur = Math.max(60.0, m.durationSeconds);
        double elapsedFrac = clamp((dur - m.secondsRemaining) / dur, 0.0, 1.0);
        // Stronger signal as the round approaches settlement.
        double sensitivity = 0.65 + (elapsedFrac * 1.45);
        double z = deltaPct * sensitivity;
        return logistic(z);
    }

    /**
     * Head-to-Head Battles: uses live 24h momentum & short-term move to price favorite vs underdog.
     */
    private static double computeBattleProb(MarketState m) {
        double momSignal = clamp(m.change24hPct / 35.0, -0.8, 0.8);
        double tickSignal = m.startPriceUsd > 0
                ? clamp(((m.currentPriceUsd - m.startPriceUsd) / m.startPriceUsd) * 100.0, -1.2, 1.2)
                : 0.0;
        return clamp(logistic(momSignal * 0.45 + tickSignal * 0.8), 0.25, 0.75);
    }

    /**
     * DEX Swap Flow: blends live 15m buys/(buys+sells) ratio with mean reversion.
     */
    private static double computeFlowProb(MarketState m) {
        int total = m.buys15m + m.sells15m;
        if (total < 4) return 0.50;
        double liveRatio = (double) m.buys15m / total;
        return clamp(0.60 * liveRatio + 0.40 * 0.50, 0.22, 0.78);
    }

    /**
     * Price Breakout Target: prices probability from % distance to target and remaining time.
     */
    private static double computeTargetProb(MarketState m) {
        if (m.targetPriceUsd <= 0 || m.currentPriceUsd <= 0) return 0.42;
        if (m.currentPriceUsd >= m.targetPriceUsd) return 0.86;
        double distPct = ((m.targetPriceUsd - m.currentPriceUsd) / m.currentPriceUsd) * 100.0;
        double timeFactor = clamp((double) m.secondsRemaining / Math.max(600.0, m.durationSeconds), 0.15, 1.0);
        // Further away & less time left -> lower probability (higher Yes odds).
        double raw = 0.52 * Math.exp(-distPct / (2.8 * Math.sqrt(timeFactor)));
        return clamp(raw, 0.10, 0.84);
    }

    /**
     * 1h Volume Surge: prices probability from current 1h volume progress toward target.
     */
    private static double computeVolumeProb(MarketState m) {
        double target = m.volumeTargetUsd > 0 ? m.volumeTargetUsd : 5_000_000.0;
        if (m.volume1hUsd >= target) return 0.88;
        double progress = clamp(m.volume1hUsd / target, 0.0, 1.0);
        return clamp(0.16 + progress * 0.66, 0.14, 0.85);
    }

    /**
     * Long-Tail Top 10 Race (#1-#100 across 24h / 7d / 30d):
     * Strategically priced by CoinGecko rank + timeframe volatility!
     */
    private static double computeSurvivalProb(MarketState m) {
        int rank = m.trendingRank > 0 ? m.trendingRank : 8;
        // Longer timeframe gives challengers a better shot and makes defenders slightly riskier.
        double tfBoost = m.durationSeconds >= 2_592_000 ? 1.35 // 30d
                : (m.durationSeconds >= 604_800 ? 1.15 : 1.0); // 7d vs 24h

        if (rank <= 10) {
            // Defender: "Stays Top 10?"
            double baseStay = switch (rank) {
                case 1, 2 -> 0.92; // Locked favorite on 24h/7d (only upset NO open)
                case 3 -> 0.89;    // Locked favorite on 24h/7d
                case 4, 5 -> 0.78;
                case 6, 7 -> 0.68;
                case 8 -> 0.60;
                default -> 0.52;
            };
            // Longer window slightly lowers stay probability.
            return clamp(baseStay - (tfBoost - 1.0) * 0.22, 0.42, 0.94);
        } else {
            // Challenger (#11-#100): "Breaks into Top 10?" -> realistic capped underdog odds (2.8x to 8.5x)
            double baseBreak;
            if (rank <= 15) baseBreak = 0.32;
            else if (rank <= 25) baseBreak = 0.24;
            else if (rank <= 40) baseBreak = 0.17;
            else if (rank <= 65) baseBreak = 0.13;
            else baseBreak = 0.105;
            return clamp(baseBreak * tfBoost, 0.10, 0.45);
        }
    }

    private static double logistic(double x) {
        return 1.0 / (1.0 + Math.exp(-x));
    }

    private static double clamp(double v, double lo, double hi) {
        return Math.max(lo, Math.min(hi, v));
    }

    private static double round2(double v) {
        return Math.round(v * 100.0) / 100.0;
    }
}
