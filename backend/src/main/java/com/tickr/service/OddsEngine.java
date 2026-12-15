package com.tickr.service;

import com.tickr.model.TickrModels.*;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Sportsbook-style fixed-odds pricing engine for tickr. (House Vault = Bookmaker).
 *
 * Designed specifically for volatile, fat-tailed Solana memecoins:
 * 1. Fat-tailed logistic probability models (no thin-tailed Gaussian explosions on 0.5% ticks).
 * 2. Volatility floor protects against flat repeated CoinGecko polling ticks.
 * 3. Smooth, monotonically differentiated Top 10 odds up to 35x — zero wall of identical 10.00x.
 * 4. Real-time book balancing from actual locked vault payouts + auto-suspension at liability cap.
 * 5. Risk-sized house overround distributed via the power method (longshots carry more margin).
 * 6. Standard sportsbook tick ladder (always rounded down in the House's favour).
 */
public final class OddsEngine {
    private static final double MIN_ODDS = 1.01;
    private static final double MAX_SHORT_ODDS = 12.0;   // 5m / 15m / 1h markets
    private static final double MAX_LONGSHOT_ODDS = 35.0; // Top 10 race longshots
    public static final double LOCKED_SIDE_MAX_ODDS = 1.08;
    public static final double MAX_COMBO_ODDS = 50.0;
    public static final double SAME_COIN_COMBO_FACTOR = 0.60;

    private static final double FEED_LATENCY_SECONDS = 30.0;
    private static final double SECONDS_PER_DAY = 86_400.0;

    /** Live CoinGecko #10 and #11 Solana memecoin market caps & 24h moves (updated every sync). */
    public static volatile double top10CutoffMcapUsd = 37_100_000.0;
    public static volatile double top11CutoffMcapUsd = 27_000_000.0;
    public static volatile double top10CutoffChange24hPct = -4.5;
    public static volatile double top11CutoffChange24hPct = -5.6;

    private OddsEngine() {}

    public record OddsPair(double sideAOdds, double sideBOdds, double impliedProbA) {}

    public record ComboPriceLeg(String symbol, double odds) {}

    // ---------------------------------------------------------------------------------------
    // Public API
    // ---------------------------------------------------------------------------------------

    /**
     * Locks obvious heavy-favorite sides to protect the House Vault while keeping bubble coins
     * (#6-#17 on 24h, #4-#29 on 7d, and virtually all coins on 30d) open and playable on BOTH sides.
     */
    public static boolean isSideLocked(MarketState m, Direction dir) {
        if (m.kind == MarketKind.SURVIVAL && m.durationSeconds >= 86_400) {
            // Entrenched Top 5 giants on 24h (or Top 3 on 7d): lock YES, keep differentiated upset NO open.
            if (dir == Direction.UP && m.trendingRank >= 1 && m.trendingRank <= 10) {
                if (m.durationSeconds <= 86_400 && (m.trendingRank <= 5 || m.marketCapUsd >= 90_000_000)) {
                    return true;
                }
                if (m.durationSeconds <= 604_800 && (m.trendingRank <= 3 || m.marketCapUsd >= 180_000_000)) {
                    return true;
                }
            }
            // Distant challengers: lock NO, keep differentiated upset YES open.
            if (dir == Direction.DOWN) {
                if (m.durationSeconds <= 86_400 && m.trendingRank >= 18) return true;
                if (m.durationSeconds <= 604_800 && m.trendingRank >= 30) return true;
            }
        }
        if (m.kind == MarketKind.TARGET && dir == Direction.UP
                && m.targetPriceUsd > 0 && m.currentPriceUsd >= m.targetPriceUsd) {
            return true;
        }
        if (m.kind == MarketKind.VOLUME && dir == Direction.UP
                && m.volumeTargetUsd > 0 && m.volume1hUsd >= m.volumeTargetUsd) {
            return true;
        }
        OddsPair op = computeOdds(m);
        double odds = dir == Direction.UP ? op.sideAOdds() : op.sideBOdds();
        return odds <= LOCKED_SIDE_MAX_ODDS;
    }

    /** Per-round net liability cap per side (across all wallets), scaled to live DEX pool depth. */
    public static double computeMaxRoundLiabilitySol(MarketState m) {
        double liq = m.liquidityUsd;
        if (liq >= 2_000_000) return 10.0;
        if (liq >= 500_000) return 3.0;
        if (liq >= 100_000) return 1.0;
        return 0.35;
    }

    public static OddsPair computeOdds(MarketState m) {
        // 1. Fair probability from fat-tailed model matching exact settlement rules.
        double fairA = clamp(fairProbability(m), 0.0025, 0.9975);

        // 2. Book balancing from real locked payout exposure.
        double capSol = Math.max(0.25, computeMaxRoundLiabilitySol(m));
        double liabA = sideLiabilitySol(m, Direction.UP);
        double liabB = sideLiabilitySol(m, Direction.DOWN);
        double lean = clamp((liabA - liabB) / (2.0 * capSol), -1.0, 1.0) * 0.10;
        double pA = clamp(fairA + lean, 0.0025, 0.9975);

        // 3. Risk-sized house margin distributed via the power method.
        double margin = computeMargin(m);
        double k = solvePowerExponent(pA, margin);
        double maxOdds = (m.kind == MarketKind.SURVIVAL && m.durationSeconds >= 86_400)
                ? MAX_LONGSHOT_ODDS
                : MAX_SHORT_ODDS;

        double rawA = 1.0 / Math.pow(pA, k);
        double rawB = 1.0 / Math.pow(1.0 - pA, k);

        // 4. Round down to sportsbook price ladder.
        double oddsA = toLadder(clamp(rawA, MIN_ODDS, maxOdds));
        double oddsB = toLadder(clamp(rawB, MIN_ODDS, maxOdds));

        // Auto-suspend a side once its liability cap is filled.
        if (liabA >= capSol * 0.98) oddsA = MIN_ODDS;
        if (liabB >= capSol * 0.98) oddsB = MIN_ODDS;

        return new OddsPair(oddsA, oddsB, fairA);
    }

    /**
     * Sportsbook Combo pricing: multiplies leg odds (compounding margin naturally) and applies
     * a same-coin correlation haircut when 2+ legs reference the same token.
     */
    public static double priceCombo(List<ComboPriceLeg> legs) {
        if (legs == null || legs.isEmpty()) return 1.0;
        Map<String, List<Double>> bySymbol = new HashMap<>();
        for (ComboPriceLeg leg : legs) {
            String key = leg.symbol() == null ? "" : leg.symbol().trim().toUpperCase();
            bySymbol.computeIfAbsent(key, x -> new ArrayList<>()).add(leg.odds());
        }
        double total = 1.0;
        for (List<Double> group : bySymbol.values()) {
            group.sort((a, b) -> Double.compare(b, a));
            for (int i = 0; i < group.size(); i++) {
                double o = group.get(i);
                total *= i == 0 ? o : 1.0 + (o - 1.0) * SAME_COIN_COMBO_FACTOR;
            }
        }
        return Math.floor(Math.min(MAX_COMBO_ODDS, total) * 100.0) / 100.0;
    }

    /**
     * Polymarket / Stake-style live mark-to-market Cash Out value for an open Single bet.
     *
     * Value = (stake * lockedOdds) * liveFairWinProb * (1 - 6.5% cash-out margin),
     * capped at 90% of max payout. Returns 0.0 (Cash Out suspended) when the position is
     * virtually dead (pWin < 4%) or inside the final TWAP lock window.
     */
    public static double computeCashOutSol(MarketState m, ActiveBet bet) {
        if (m == null || bet == null || bet.stakeSol() <= 0) return 0.0;
        int lockCutoff = Math.max(15, m.twapWindowSeconds);
        if (m.secondsRemaining <= lockCutoff) return 0.0;

        OddsPair op = computeOdds(m);
        double pWinNow = bet.direction() == Direction.UP
                ? op.impliedProbA()
                : (1.0 - op.impliedProbA());
        if (pWinNow < 0.04) return 0.0;

        double potentialPayout = bet.stakeSol() * bet.lockedOdds();
        double cashOutSpread = 0.065; // 6.5% sportsbook cash-out margin protecting House Vault
        double raw = potentialPayout * pWinNow * (1.0 - cashOutSpread);
        double capped = Math.min(raw, potentialPayout * 0.90);
        double rounded = Math.floor(capped * 10000.0) / 10000.0;
        return rounded >= 0.005 ? rounded : 0.0;
    }

    // ---------------------------------------------------------------------------------------
    // Step 1: Fat-tailed fair probability models
    // ---------------------------------------------------------------------------------------

    private static double fairProbability(MarketState m) {
        return switch (m.kind) {
            case UP_DOWN, BATTLE -> digitalProb(m, m.startPriceUsd, false);
            case TARGET -> digitalProb(m, m.targetPriceUsd, true);
            case BUY_SELL -> flowProb(m);
            case VOLUME -> volumeProb(m);
            case SURVIVAL -> survivalProb(m);
        };
    }

    /**
     * Fat-tailed logistic digital probability P(TWAP at expiry >= refPrice).
     * Uses realistic Solana memecoin volatility floors so a 0.5% tick never explodes to 1.01x/10x.
     */
    private static double digitalProb(MarketState m, double refPrice, boolean isTarget) {
        if (refPrice <= 0 || m.currentPriceUsd <= 0) return 0.5;
        if (isTarget && m.currentPriceUsd >= refPrice) return 0.96;

        double sigmaSec = sigmaPerSecond(m);
        double rem = Math.max(5.0, m.secondsRemaining);
        double w = Math.max(0.0, Math.min(m.twapWindowSeconds, rem));
        double effSeconds = Math.max(rem * 0.45, rem - (0.55 * w)) + FEED_LATENCY_SECONDS;
        double sigma = Math.max(isTarget ? 0.014 : 0.0045, sigmaSec * Math.sqrt(effSeconds));

        double flow = orderFlowSignal(m);
        double slope = clamp(historySlopePct(m) / 2.5, -1.0, 1.0);
        double drift = (flow * 0.14 + slope * 0.08) * sigma;

        double z = (Math.log(m.currentPriceUsd / refPrice) + drift) / sigma;
        // Logistic CDF (heavier tails than Gaussian — matches real memecoin jump distribution).
        return logisticCdf(z, 1.45);
    }

    /**
     * Rolling 15m DEX buy/sell flow probability.
     * Accounts for the remaining turnover window and realistic memecoin buy/sell burstiness.
     */
    private static double flowProb(MarketState m) {
        int buys = Math.max(0, m.buys15m);
        int sells = Math.max(0, m.sells15m);
        int n = buys + sells;
        if (n < 2) return 0.50;

        double dur = Math.max(300.0, m.durationSeconds);
        double remFrac = clamp((Math.max(0, m.secondsRemaining) + FEED_LATENCY_SECONDS) / dur, 0.08, 1.0);

        // Shrink toward 50% when sample count is small or plenty of time remains.
        double priorWeight = 14.0 + 18.0 * remFrac;
        double shrunkBuyShare = (buys + 0.5 * priorWeight) / (n + priorWeight);

        double sd = Math.max(0.08, 0.18 * Math.sqrt(remFrac) + 0.35 / Math.sqrt(n + 10.0));
        double z = (shrunkBuyShare - 0.50) / sd;
        return logisticCdf(z, 1.55);
    }

    /**
     * 1h Volume Surge probability: blends current hourly run-rate with 24h average pace.
     */
    private static double volumeProb(MarketState m) {
        double target = m.volumeTargetUsd > 0 ? m.volumeTargetUsd : 50_000.0;
        double v1h = Math.max(0.0, m.volume1hUsd);
        if (v1h >= target) return 0.96;

        double dur = Math.max(600.0, m.durationSeconds);
        double remFrac = clamp((Math.max(0, m.secondsRemaining) + FEED_LATENCY_SECONDS) / dur, 0.05, 1.0);
        double baselineHourly = m.volume24hUsd > 0 ? m.volume24hUsd / 24.0 : Math.max(v1h, target * 0.70);

        // Expected ending 1h rolling volume
        double pace = 0.55 * Math.max(v1h, baselineHourly * 0.4) + 0.45 * baselineHourly;
        double expected = Math.max(1.0, (1.0 - remFrac) * v1h + remFrac * pace * 1.15);

        double sigma = Math.max(0.28, 0.65 * Math.sqrt(remFrac));
        double z = Math.log(expected / target) / sigma;
        return logisticCdf(z, 1.45);
    }

    /**
     * Top 10 Race (#1-#100 across 24h / 7d / 30d) + 15m Trending Survival:
     * Uses fat-tailed log-market-cap distance to the live CoinGecko #10/#11 cutoff plus rank-slot
     * difficulty and live 24h momentum. Every rank from #1 to #100 gets its own realistic, smooth
     * price — bubble coins (#6-#17 on 24h) stay playable on BOTH sides, while giants (#1-#5) and
     * deep challengers (#18+) get smoothly differentiated upset odds up to 35x instead of a flat 10x.
     */
    private static double survivalProb(MarketState m) {
        // Short-term 15m Trending Survival (non-Top-10 race)
        if (m.durationSeconds < 86_400) {
            int r = m.trendingRank > 0 ? m.trendingRank : 6;
            double flow = orderFlowSignal(m);
            double mom = clamp(m.change24hPct / 60.0, -0.6, 0.6);
            double z = (8.5 - r) * 0.24 + flow * 0.45 + mom * 0.35;
            return clamp(logisticCdf(z, 1.2), 0.14, 0.86);
        }

        int rank = m.trendingRank > 0 ? m.trendingRank : 8;
        double days = Math.max(1.0, m.durationSeconds / SECONDS_PER_DAY);

        // Two Solana memecoins share ~70% SOL beta, so their *relative* daily spread volatility
        // is ~16-22% (not 40%!), lifted moderately by live volume/mcap turnover & momentum divergence.
        double mcap = m.marketCapUsd;
        double cut10 = Math.max(1_000_000.0, top10CutoffMcapUsd);
        double cut11 = Math.max(1_000_000.0, top11CutoffMcapUsd);
        double refChg24h = rank <= 10 ? top11CutoffChange24hPct : top10CutoffChange24hPct;

        // Relative momentum divergence vs the cutoff coin (strips out shared SOL market moves!)
        double relMomPct = m.change24hPct - refChg24h;
        double turnover = (mcap > 0 && m.volume24hUsd > 0)
                ? clamp(m.volume24hUsd / mcap, 0.0, 1.5)
                : 0.10;

        double relDailyVol = clamp(
                0.155 + turnover * 0.09 + Math.abs(relMomPct) / 220.0,
                0.155,
                0.28
        );
        double horizonVol = relDailyVol * Math.sqrt(days);

        double flowSig = orderFlowSignal(m);
        double drift = (clamp(relMomPct / 35.0, -1.0, 1.0) * 0.09 + flowSig * 0.04) * Math.sqrt(days);

        if (rank <= 10) {
            // Defender: market-cap cushion above #11 + extra rank slots
            double logGap = mcap > 0
                    ? Math.log(Math.max(mcap, cut11 * 1.01) / cut11)
                    : (11 - rank) * 0.22;
            double rankCushion = Math.pow(10 - rank, 1.05) * 0.065;
            double z = (logGap + rankCushion + drift) / horizonVol;
            return clamp(logisticCdf(z, 1.05), 0.50, 0.9975);
        } else {
            // Challenger (#11-#100): exact market-cap jump needed above #10 + queue slots ahead
            double logGapNeeded = mcap > 0
                    ? Math.log(Math.max(cut10, mcap * 1.01) / mcap)
                    : 0.28 + (rank - 11) * 0.12;
            double queueHurdle = Math.pow(rank - 11, 0.78) * 0.065;
            // High-turnover challengers have a slight breakout edge
            double turnoverEdge = clamp((turnover - 0.12) * 0.08, -0.02, 0.06);
            double z = (-logGapNeeded - queueHurdle - 0.04 + turnoverEdge + drift) / horizonVol;
            return clamp(logisticCdf(z, 1.05), 0.0025, 0.48);
        }
    }

    // ---------------------------------------------------------------------------------------
    // Step 2: Real exposure from locked payouts
    // ---------------------------------------------------------------------------------------

    private static double sideLiabilitySol(MarketState m, Direction dir) {
        double payout = dir == Direction.UP ? m.upPayoutSol : m.downPayoutSol;
        double stake = dir == Direction.UP ? m.upPoolSol : m.downPoolSol;
        return Math.max(0.0, payout - stake);
    }

    // ---------------------------------------------------------------------------------------
    // Step 3: Risk-sized house overround (power method)
    // ---------------------------------------------------------------------------------------

    static double computeMargin(MarketState m) {
        double liq = m.liquidityUsd;
        double margin;
        if (liq >= 2_000_000) margin = 0.045;
        else if (liq >= 500_000) margin = 0.055;
        else if (liq >= 100_000) margin = 0.070;
        else margin = 0.085;

        margin += switch (m.kind) {
            case SURVIVAL -> 0.025;
            case VOLUME, BUY_SELL -> 0.020;
            case TARGET -> 0.015;
            default -> 0.0;
        };

        if (!m.liveCoinGeckoBacked) margin += 0.010;

        double dur = Math.max(60.0, m.durationSeconds);
        double remFrac = clamp(m.secondsRemaining / dur, 0.0, 1.0);
        if (remFrac < 0.25) margin += (0.25 - remFrac) * 0.10;

        return clamp(margin, 0.045, 0.15);
    }

    private static double solvePowerExponent(double p, double margin) {
        double target = 1.0 + margin;
        double lo = 0.01, hi = 1.0;
        for (int i = 0; i < 60; i++) {
            double mid = 0.5 * (lo + hi);
            double sum = Math.pow(p, mid) + Math.pow(1.0 - p, mid);
            if (sum > target) lo = mid;
            else hi = mid;
        }
        return 0.5 * (lo + hi);
    }

    // ---------------------------------------------------------------------------------------
    // Step 4: Sportsbook price ladder (always rounded down)
    // ---------------------------------------------------------------------------------------

    static double toLadder(double odds) {
        double step;
        if (odds < 2.0) step = 0.01;
        else if (odds < 3.0) step = 0.02;
        else if (odds < 5.0) step = 0.05;
        else if (odds < 10.0) step = 0.10;
        else if (odds < 20.0) step = 0.50;
        else step = 1.00;
        double r = Math.floor(odds / step + 1e-9) * step;
        return Math.round(r * 100.0) / 100.0;
    }

    // ---------------------------------------------------------------------------------------
    // Volatility & live data signals
    // ---------------------------------------------------------------------------------------

    /**
     * Per-second volatility with a realistic memecoin floor.
     * Flat repeated CoinGecko polling ticks can NEVER crush sigma below the coin's baseline floor;
     * realized volatility can only lift sigma higher when the coin is actively pumping/dumping.
     */
    private static double sigmaPerSecond(MarketState m) {
        // Baseline daily volatility floor by asset tier (memecoins are genuinely volatile!)
        double tierDailyFloor;
        if (m.marketCapUsd >= 500_000_000 || "SOL".equalsIgnoreCase(m.symbol)) {
            tierDailyFloor = 0.09; // SOL / large-cap
        } else if (m.marketCapUsd >= 40_000_000 || m.liquidityUsd >= 2_000_000) {
            tierDailyFloor = 0.18; // Top 10 major memecoins (TRUMP, PENGU, BONK, WIF, FARTCOIN)
        } else if (m.liquidityUsd >= 300_000) {
            tierDailyFloor = 0.28; // Mid-cap Solana memecoins
        } else {
            tierDailyFloor = 0.42; // Micro-cap DEX trenches
        }

        double dailyPrior = clamp(
                Math.max(tierDailyFloor, Math.abs(m.change24hPct) / 100.0 * 0.85 + 0.10),
                tierDailyFloor,
                0.75
        );
        double priorSec = dailyPrior / Math.sqrt(SECONDS_PER_DAY);

        List<PriceSample> hist = m.priceHistory;
        if (hist == null || hist.size() < 6) return priorSec;

        double sumSq = 0.0;
        int movedTicks = 0;
        for (int i = 1; i < hist.size(); i++) {
            double p0 = hist.get(i - 1).priceUsd();
            double p1 = hist.get(i).priceUsd();
            if (p0 > 0 && p1 > 0 && p0 != p1) {
                double r = Math.log(p1 / p0);
                sumSq += r * r;
                movedTicks++;
            }
        }
        double spanSec = (hist.get(hist.size() - 1).timestampMs() - hist.get(0).timestampMs()) / 1000.0;
        if (spanSec < 15.0 || movedTicks < 2) return priorSec;

        double realizedSec = Math.sqrt(sumSq / spanSec);
        // Never allow stale/flat polling ticks to crush volatility below the coin's floor!
        return clamp(Math.max(priorSec, 0.55 * realizedSec + 0.45 * priorSec), priorSec, priorSec * 3.5);
    }

    private static double orderFlowSignal(MarketState m) {
        int buys = Math.max(0, m.buys15m);
        int sells = Math.max(0, m.sells15m);
        int total = buys + sells;
        if (total == 0) return 0.0;
        return clamp((buys - sells) / (total + 14.0), -1.0, 1.0);
    }

    private static double historySlopePct(MarketState m) {
        List<PriceSample> hist = m.priceHistory;
        if (hist == null || hist.size() < 6) return 0.0;
        int n = hist.size();
        int recentStart = Math.max(0, n - 4);
        int earlierStart = Math.max(0, n - 12);
        int earlierCount = recentStart - earlierStart;
        if (earlierCount <= 0) return 0.0;
        double recentAvg = 0.0;
        for (int i = recentStart; i < n; i++) recentAvg += hist.get(i).priceUsd();
        recentAvg /= (n - recentStart);
        double earlierAvg = 0.0;
        for (int i = earlierStart; i < recentStart; i++) earlierAvg += hist.get(i).priceUsd();
        earlierAvg /= earlierCount;
        if (earlierAvg <= 0) return 0.0;
        return ((recentAvg - earlierAvg) / earlierAvg) * 100.0;
    }

    /** Fat-tailed logistic CDF: 1 / (1 + exp(-scale * x)). */
    private static double logisticCdf(double x, double scale) {
        double v = clamp(x * scale, -18.0, 18.0);
        return 1.0 / (1.0 + Math.exp(-v));
    }

    private static double clamp(double v, double lo, double hi) {
        return Math.max(lo, Math.min(hi, v));
    }
}
