package com.tickr.service;

import com.tickr.model.TickrModels.*;
import java.util.List;

/**
 * Quantitative Multi-Factor Fixed-Odds Pricing Engine for tickr. (User Funds vs. House Vault).
 *
 * Dynamically prices every market in real time using:
 * 1. Realized volatility (sigma) computed from live tick-by-tick priceHistory
 * 2. Live 15m Solana DEX order-flow imbalance (buys15m vs sells15m)
 * 3. Short-term price-history momentum slope + 24h CoinGecko % trend
 * 4. Volume-to-liquidity turnover & hourly run-rate projections
 * 5. Liquidity-adjusted & late-round dynamic house overround to protect the House Vault
 * 6. Real-time pool-imbalance exposure shading (Sybil & whale defense)
 */
public final class OddsEngine {
    private static final double MIN_ODDS = 1.05;
    private static final double MAX_ODDS = 10.0;
    public static final double LOCKED_SIDE_MAX_ODDS = 1.08;

    private OddsEngine() {}

    public record OddsPair(double sideAOdds, double sideBOdds, double impliedProbA) {}

    /**
     * Returns true when a side is an obvious heavy favorite (e.g. #1-#3 staying Top 10,
     * already-hit target/volume, or any side priced <= 1.08x) and must be locked to protect the House Vault.
     */
    public static boolean isSideLocked(MarketState m, Direction dir) {
        if (m.kind == MarketKind.SURVIVAL) {
            // Entrenched Top 10 defenders cannot be farmed for free "Yes" payouts:
            // - 24h: #1-#7 (or any Top 10 with >= $120M CoinGecko market cap) -> Lock YES, allow upset NO.
            // - 7d:  #1-#5 (or any Top 10 with >= $250M CoinGecko market cap) -> Lock YES, allow upset NO.
            if (dir == Direction.UP && m.trendingRank >= 1 && m.trendingRank <= 10) {
                if (m.durationSeconds <= 86_400 && (m.trendingRank <= 7 || m.marketCapUsd >= 120_000_000)) {
                    return true;
                }
                if (m.durationSeconds <= 604_800 && (m.trendingRank <= 5 || m.marketCapUsd >= 250_000_000)) {
                    return true;
                }
            }
            // Deep-rank challengers cannot be farmed for free "No" payouts:
            // - 24h: #20-#100 -> Lock NO, allow upset YES.
            // - 7d:  #35-#100 -> Lock NO, allow upset YES.
            if (dir == Direction.DOWN) {
                if (m.durationSeconds <= 86_400 && m.trendingRank >= 20) {
                    return true;
                }
                if (m.durationSeconds <= 604_800 && m.trendingRank >= 35) {
                    return true;
                }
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

    /**
     * Global Per-Round Net Liability Cap (wallet-agnostic Sybil & whale-manipulation defense).
     * Scaled directly to CoinGecko's live DEX pool liquidityUsd.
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
        double shade = clamp(imbalanceSol / Math.max(capSol, 0.25), -1.0, 1.0) * 0.24;
        probA = clamp(probA + shade, 0.06, 0.93);
        double probB = 1.0 - probA;

        // Liquidity-adjusted & late-round dynamic house overround to protect the House Vault.
        double efficiency = computePayoutEfficiency(m);

        double oddsA = round2(clamp(efficiency / probA, MIN_ODDS, MAX_ODDS));
        double oddsB = round2(clamp(efficiency / probB, MIN_ODDS, MAX_ODDS));
        return new OddsPair(oddsA, oddsB, probA);
    }

    /**
     * Vault-protecting dynamic payout efficiency (house margin):
     * - Deep liquidity (>= $2M): ~5% overround (0.95)
     * - Mid liquidity ($500K-$2M): ~6.5% overround (0.935)
     * - Small liquidity ($100K-$500K): ~8% overround (0.92)
     * - Micro liquidity (< $100K): ~10% overround (0.90)
     * - Final 25% of round: extra 2.5% margin against late-round sniping.
     */
    private static double computePayoutEfficiency(MarketState m) {
        double liq = m.liquidityUsd;
        double eff;
        if (liq >= 2_000_000) eff = 0.950;
        else if (liq >= 500_000) eff = 0.935;
        else if (liq >= 100_000) eff = 0.920;
        else eff = 0.900;

        double dur = Math.max(60.0, m.durationSeconds);
        double remFrac = clamp(m.secondsRemaining / dur, 0.0, 1.0);
        if (remFrac < 0.25) {
            eff -= (0.25 - remFrac) * 0.10; // up to -2.5% extra margin near expiry
        }
        return clamp(eff, 0.87, 0.955);
    }

    /**
     * 5m / 15m Up or Down: Digital-option style Phi(d2) pricing using:
     * - Live log-distance ln(current / entry)
     * - Realized tick volatility sigma from priceHistory scaled by sqrt(remaining time)
     * - Live 15m DEX buy/sell order-flow drift + short-term history slope + 24h momentum
     */
    private static double computeUpDownProb(MarketState m) {
        if (m.startPriceUsd <= 0 || m.currentPriceUsd <= 0) return 0.50;

        double logDist = Math.log(m.currentPriceUsd / m.startPriceUsd); // e.g. +0.005 for +0.5%
        double dur = Math.max(60.0, m.durationSeconds);
        double remFrac = clamp(m.secondsRemaining / dur, 0.03, 1.0);

        // Realized round-scale volatility (as a fraction, e.g. 0.004 = 0.4% per round)
        double roundVol = computeRoundVolatility(m);
        double remVol = Math.max(0.0008, roundVol * Math.sqrt(remFrac));

        // Multi-factor drift from live DEX buy/sell flow, recent price slope, and 24h trend
        double flowSig = computeOrderFlowSignal(m);         // [-1, +1]
        double slopeSig = clamp(computeHistorySlopePct(m) / 2.0, -1.0, 1.0);
        double mom24h = clamp(m.change24hPct / 40.0, -1.0, 1.0);
        double drift = (flowSig * 0.28 + slopeSig * 0.22 + mom24h * 0.14) * remVol;

        double z = (logDist + drift) / remVol;
        return clamp(normalCdf(z), 0.07, 0.93);
    }

    /**
     * Head-to-Head Battles: blends live round % delta, tick-history velocity,
     * 15m DEX buy/sell pressure, 24h CoinGecko momentum, and liquidity depth.
     */
    private static double computeBattleProb(MarketState m) {
        double dur = Math.max(60.0, m.durationSeconds);
        double elapsedFrac = clamp((dur - m.secondsRemaining) / dur, 0.0, 1.0);

        double tickDeltaPct = m.startPriceUsd > 0
                ? ((m.currentPriceUsd - m.startPriceUsd) / m.startPriceUsd) * 100.0
                : 0.0;
        double slopePct = computeHistorySlopePct(m);
        double flowSig = computeOrderFlowSignal(m);
        double mom24h = clamp(m.change24hPct / 30.0, -1.2, 1.2);
        double volScale = Math.max(0.45, computeRoundVolatility(m) * 100.0);

        // Weight live price lead heavier as round approaches settlement.
        double liveLead = (tickDeltaPct / volScale) * (0.45 + 0.85 * elapsedFrac);
        double preFactors = (mom24h * 0.35 + flowSig * 0.45 + clamp(slopePct / volScale, -1.0, 1.0) * 0.30)
                * (1.0 - 0.45 * elapsedFrac);

        return clamp(normalCdf(liveLead + preFactors), 0.14, 0.86);
    }

    /**
     * DEX Swap Flow: Bayesian Beta-Binomial shrinkage on live 15m buys vs sells,
     * boosted by elapsed window progress, live price-history slope, and 24h momentum.
     */
    private static double computeFlowProb(MarketState m) {
        int buys = Math.max(0, m.buys15m);
        int sells = Math.max(0, m.sells15m);
        int total = buys + sells;

        double dur = Math.max(60.0, m.durationSeconds);
        double elapsedFrac = clamp((dur - m.secondsRemaining) / dur, 0.0, 1.0);

        // Prior mean nudged slightly by recent price slope & 24h momentum
        double slopeNudge = clamp(computeHistorySlopePct(m) / 5.0, -0.10, 0.10);
        double momNudge = clamp(m.change24hPct / 150.0, -0.06, 0.06);
        double priorMean = clamp(0.50 + slopeNudge + momNudge, 0.36, 0.64);

        if (total < 3) return priorMean;

        // Bayesian shrinkage: stronger confidence with more swaps and less time remaining
        double priorWeight = 16.0 * (1.0 - 0.45 * elapsedFrac);
        double shrunkBuyShare = (buys + priorWeight * priorMean) / (total + priorWeight);

        // Convert lead in buy-share into final-winner probability
        double stdErr = 0.5 / Math.sqrt(Math.max(12.0, total * (1.0 + elapsedFrac)));
        double z = (shrunkBuyShare - 0.50) / Math.max(0.06, stdErr * (1.4 - 0.6 * elapsedFrac));
        return clamp(normalCdf(z), 0.10, 0.90);
    }

    /**
     * Price Breakout Target: Barrier-touch probability from log-distance to target,
     * realized volatility from priceHistory, remaining time, live DEX buy flow, and 24h momentum.
     */
    private static double computeTargetProb(MarketState m) {
        if (m.targetPriceUsd <= 0 || m.currentPriceUsd <= 0) return 0.35;
        if (m.currentPriceUsd >= m.targetPriceUsd) return 0.94; // Locks Yes

        double logDistToTarget = Math.log(m.targetPriceUsd / m.currentPriceUsd); // > 0
        double dur = Math.max(300.0, m.durationSeconds);
        double remFrac = clamp(m.secondsRemaining / dur, 0.04, 1.0);

        // Volatility scaled to remaining time in the target window
        double baseVol = Math.max(0.012, computeRoundVolatility(m) * 1.8);
        double remVol = Math.max(0.004, baseVol * Math.sqrt(remFrac));

        // Drift from live order flow + 24h momentum + recent history velocity
        double flowSig = computeOrderFlowSignal(m);
        double slopeSig = clamp(computeHistorySlopePct(m) / 3.0, -1.0, 1.0);
        double mom24h = clamp(m.change24hPct / 50.0, -1.0, 1.0);
        double drift = (flowSig * 0.25 + slopeSig * 0.20 + mom24h * 0.22) * remVol;

        // Reflection-principle style touch probability ~ 1.65 * Phi((-dist + drift) / remVol)
        double z = (-logDistToTarget + drift) / remVol;
        double touchProb = 1.65 * normalCdf(z);
        return clamp(touchProb, 0.09, 0.88);
    }

    /**
     * 1h Volume Surge: projects remaining-window volume using current 1h volume progress,
     * 24h average hourly run-rate, live 15m swap velocity, and remaining time.
     */
    private static double computeVolumeProb(MarketState m) {
        double target = m.volumeTargetUsd > 0 ? m.volumeTargetUsd : 5_000_000.0;
        if (m.volume1hUsd >= target) return 0.94; // Locks Yes

        double dur = Math.max(600.0, m.durationSeconds);
        double remFrac = clamp(m.secondsRemaining / dur, 0.03, 1.0);
        double elapsedFrac = 1.0 - remFrac;

        double progress = clamp(m.volume1hUsd / target, 0.0, 1.0);
        double baselineHourly = m.volume24hUsd > 0 ? (m.volume24hUsd / 24.0) : target * 0.75;
        // Live 15m swap activity boost (high activity accelerates volume)
        int swaps15m = m.buys15m + m.sells15m;
        double activityMult = swaps15m > 0 ? clamp(0.75 + Math.log1p(swaps15m) * 0.14, 0.75, 1.55) : 1.0;

        // Projected remaining volume if pace continues
        double currentPaceHourly = elapsedFrac > 0.15 ? (m.volume1hUsd / elapsedFrac) : baselineHourly;
        double blendedPace = 0.55 * currentPaceHourly + 0.45 * baselineHourly * activityMult;
        double expectedTotal = m.volume1hUsd + blendedPace * remFrac;

        double ratio = expectedTotal / target;
        double z = (ratio - 1.0) / Math.max(0.18, 0.42 * Math.sqrt(remFrac));
        double prob = 0.65 * normalCdf(z) + 0.35 * progress;
        return clamp(prob, 0.10, 0.89);
    }

    /**
     * Top 10 Race (#1-#100 across 24h / 7d / 30d):
     * Factors CoinGecko rank + CoinGecko marketCapUsd cushion + liquidityUsd stability +
     * timeframe + live 24h % momentum + 15m DEX buy/sell flow.
     *
     * Entrenched high-mcap Top 10 coins (e.g. TRUMP, BONK, WIF, FARTCOIN) have 92%-98% stay
     * probability over 24h (locking Yes), while bubble coins (#9-#12) have active two-way odds.
     */
    private static double computeSurvivalProb(MarketState m) {
        int rank = m.trendingRank > 0 ? m.trendingRank : 8;
        boolean is24h = m.durationSeconds <= 86_400;
        boolean is7d = !is24h && m.durationSeconds <= 604_800;

        // Live CoinGecko momentum & DEX order-flow signals
        double mom24h = clamp(m.change24hPct / 50.0, -1.0, 1.0);
        double flowSig = computeOrderFlowSignal(m);

        // CoinGecko Market Cap & Liquidity stability cushion (protects vault on entrenched blue-chips)
        double mcap = m.marketCapUsd;
        double mcapCushion = 0.0;
        if (mcap >= 500_000_000) mcapCushion = 0.14;
        else if (mcap >= 200_000_000) mcapCushion = 0.11;
        else if (mcap >= 100_000_000) mcapCushion = 0.08;
        else if (mcap >= 50_000_000) mcapCushion = 0.05;
        else if (mcap > 0 && mcap < 15_000_000) mcapCushion = -0.05;

        double liqCushion = m.liquidityUsd >= 2_000_000 ? 0.04
                : (m.liquidityUsd >= 500_000 ? 0.02 : -0.02);

        if (rank <= 10) {
            // 24h base stay probability: #1-#7 are near-locks (90-97%); only #9-#10 are truly on the bubble.
            double baseStay24h = switch (rank) {
                case 1, 2 -> 0.97;
                case 3, 4 -> 0.96;
                case 5, 6 -> 0.94;
                case 7 -> 0.91;
                case 8 -> 0.87;
                case 9 -> 0.80;
                default -> 0.68; // #10 right on the bubble!
            };
            // Longer windows introduce real rotation risk, scaled by rank & mcap cushion
            double tfDecay = is24h ? 0.0 : (is7d ? 0.07 : 0.17);
            double dynamicShift = mom24h * 0.06 + flowSig * 0.03 + (mcapCushion + liqCushion) * (is24h ? 1.0 : 0.7);
            return clamp(baseStay24h - tfDecay + dynamicShift, 0.42, 0.96);
        } else {
            // Challengers (#11-#100): breaking Top 10 requires bridging the CoinGecko market-cap gap
            double baseBreak24h;
            if (rank == 11) baseBreak24h = 0.28;
            else if (rank == 12) baseBreak24h = 0.22;
            else if (rank <= 15) baseBreak24h = 0.15;
            else if (rank <= 25) baseBreak24h = 0.09;
            else if (rank <= 45) baseBreak24h = 0.06;
            else baseBreak24h = 0.04;

            double tfMult = is24h ? 1.0 : (is7d ? 1.55 : 2.35);
            // Only challengers with real mcap + strong 24h pump + buy flow get meaningful boost
            double mcapPenalty = (mcap > 0 && mcap < 10_000_000) ? 0.65 : 1.0;
            double momentumMult = 1.0 + clamp(mom24h * 0.35 + flowSig * 0.18, -0.35, 0.55);
            return clamp(baseBreak24h * tfMult * mcapPenalty * momentumMult, 0.06, 0.45);
        }
    }

    /**
     * Estimates per-round fractional volatility from live tick-by-tick priceHistory,
     * blended with 24h absolute % change and pool liquidity depth.
     */
    private static double computeRoundVolatility(MarketState m) {
        double durMinutes = Math.max(1.0, m.durationSeconds / 60.0);
        // Baseline from 24h change scaled down to round duration via sqrt(t)
        double dailyAbs = Math.max(0.04, Math.min(0.65, Math.abs(m.change24hPct) / 100.0 + 0.06));
        double priorRoundVol = dailyAbs * Math.sqrt(durMinutes / 1440.0);

        // Thinner liquidity pools have higher intrinsic volatility
        if (m.liquidityUsd < 100_000) priorRoundVol *= 1.45;
        else if (m.liquidityUsd < 500_000) priorRoundVol *= 1.20;

        List<PriceSample> hist = m.priceHistory;
        if (hist == null || hist.size() < 4) {
            return clamp(priorRoundVol, 0.0025, 0.12);
        }

        // Compute realized tick-to-tick log-return standard deviation over recent samples
        int start = Math.max(1, hist.size() - 24);
        double sumSq = 0.0;
        int n = 0;
        for (int i = start; i < hist.size(); i++) {
            double p0 = hist.get(i - 1).priceUsd();
            double p1 = hist.get(i).priceUsd();
            if (p0 > 0 && p1 > 0) {
                double r = Math.log(p1 / p0);
                sumSq += r * r;
                n++;
            }
        }
        if (n < 3) return clamp(priorRoundVol, 0.0025, 0.12);

        double perTickVol = Math.sqrt(sumSq / n);
        // Scale ~3s tick vol to full round duration
        double ticksPerRound = Math.max(10.0, m.durationSeconds / 3.0);
        double realizedRoundVol = perTickVol * Math.sqrt(ticksPerRound);

        // Blend realized tick volatility with CoinGecko 24h prior (prevents flat-tick overconfidence)
        double blended = 0.55 * realizedRoundVol + 0.45 * priorRoundVol;
        return clamp(blended, 0.0025, 0.15);
    }

    /**
     * Live 15m DEX buy/sell pressure in [-1, +1] with Bayesian damping for low swap counts.
     */
    private static double computeOrderFlowSignal(MarketState m) {
        int buys = Math.max(0, m.buys15m);
        int sells = Math.max(0, m.sells15m);
        int total = buys + sells;
        if (total == 0) return 0.0;
        return clamp((buys - sells) / (total + 12.0), -1.0, 1.0);
    }

    /**
     * Recent short-term % price slope from priceHistory (last 4 ticks vs earlier window).
     */
    private static double computeHistorySlopePct(MarketState m) {
        List<PriceSample> hist = m.priceHistory;
        if (hist == null || hist.size() < 6) return 0.0;
        int n = hist.size();
        int recentStart = Math.max(0, n - 4);
        int earlierStart = Math.max(0, n - 12);
        double recentAvg = 0.0;
        for (int i = recentStart; i < n; i++) recentAvg += hist.get(i).priceUsd();
        recentAvg /= (n - recentStart);

        double earlierAvg = 0.0;
        int earlierCount = recentStart - earlierStart;
        if (earlierCount <= 0) return 0.0;
        for (int i = earlierStart; i < recentStart; i++) earlierAvg += hist.get(i).priceUsd();
        earlierAvg /= earlierCount;

        if (earlierAvg <= 0) return 0.0;
        return ((recentAvg - earlierAvg) / earlierAvg) * 100.0;
    }

    /**
     * Standard Normal CDF Phi(x) via Abramowitz & Stegun fast approximation (max error < 1.5e-7).
     */
    private static double normalCdf(double x) {
        double sign = x < 0 ? -1.0 : 1.0;
        double z = Math.abs(x) / Math.sqrt(2.0);
        double t = 1.0 / (1.0 + 0.3275911 * z);
        double poly = (((((1.061405429 * t - 1.453152027) * t) + 1.421413741) * t
                - 0.284496736) * t + 0.254829592) * t;
        double erf = 1.0 - poly * Math.exp(-z * z);
        return 0.5 * (1.0 + sign * erf);
    }

    private static double clamp(double v, double lo, double hi) {
        return Math.max(lo, Math.min(hi, v));
    }

    private static double round2(double v) {
        return Math.round(v * 100.0) / 100.0;
    }
}
