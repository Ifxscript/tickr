package com.tickr.model;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;

public class TickrModels {

    public enum Direction { UP, DOWN }

    public enum MarketKind {
        UP_DOWN, BATTLE, BUY_SELL, TARGET, SURVIVAL, VOLUME
    }

    public enum LiquidityTier { VERIFIED, WATCH }

    public record PriceSample(
            long timestampMs,
            double priceUsd,
            boolean inTwapWindow
    ) {}

    public static class MarketState {
        public String id;
        public String symbol;
        public String name;
        public String tokenAddress;
        public String imageUrl;
        public String opponentSymbol;
        public String opponentImageUrl;
        public String dexName;
        public double liquidityUsd;
        public double volume24hUsd;
        public double volume1hUsd;
        public double volumeTargetUsd;
        public double change24hPct;
        public double marketCapUsd;
        public double totalSupply;
        public double circulatingSupply;
        public double lockedSupply;
        public String launchedAt;
        public String launchPlatform;
        public int buys15m;
        public int sells15m;
        public int trendingRank;
        public LiquidityTier tier;
        public MarketKind kind;
        public String title;
        public String sideALabel;
        public String sideBLabel;
        public String settlementSource;

        public int roundId;
        public String timeframeLabel;
        public int durationSeconds;
        public int twapWindowSeconds;
        public double startPriceUsd;
        public double currentPriceUsd;
        public double targetPriceUsd;
        public int secondsRemaining;
        public double upPoolSol;
        public double downPoolSol;
        /** Total locked payouts (stake x odds) per side, used by the odds engine for exposure. */
        public double upPayoutSol;
        public double downPayoutSol;
        public double sideAOdds = 1.91;
        public double sideBOdds = 1.91;
        /** Live fair win probability for Side A (0..1), used by live mark-to-market Cash Out. */
        public double fairProbA = 0.5;
        public boolean liveCoinGeckoBacked;
        public List<PriceSample> priceHistory = new ArrayList<>();

        public double totalPoolSol() {
            return upPoolSol + downPoolSol;
        }

        public double upShare() {
            double total = totalPoolSol();
            if (total <= 0) return 0.5;
            return Math.max(0.05, Math.min(0.95, upPoolSol / total));
        }

        public boolean isInTwapWindow() {
            return secondsRemaining <= twapWindowSeconds;
        }
    }

    public record ActiveBet(
            String id,
            String walletAddress,
            String marketId,
            String symbol,
            int roundId,
            String timeframeLabel,
            Direction direction,
            double stakeSol,
            double lockedOdds,
            double entryPriceUsd,
            long placedAtMs,
            String txSignature,
            String copiedFromHandle
    ) {}

    public record ComboLeg(
            String marketId,
            String symbol,
            String title,
            int roundId,
            String timeframeLabel,
            Direction direction,
            String sideLabel,
            double lockedOdds,
            String status // PENDING, WON, LOST
    ) {}

    public record ComboBet(
            String id,
            String walletAddress,
            double stakeSol,
            double totalOdds,
            double potentialPayoutSol,
            String status, // OPEN, WON, LOST
            long placedAtMs,
            String txSignature,
            String payoutTxSignature,
            List<ComboLeg> legs
    ) {}

    public record SettledRound(
            String id,
            String marketId,
            String symbol,
            String dexName,
            int roundId,
            String timeframeLabel,
            double startPriceUsd,
            double settledTwapUsd,
            Direction winningDirection,
            double totalPoolSol,
            double feeSol,
            List<PriceSample> twapSamples,
            long settledAtMs,
            String settlementTxSignature,
            String settlementSource,
            boolean liveCoinGeckoBacked
    ) {}

    public record CopySubscription(
            String walletAddress,
            String predictorHandle,
            double budgetSol,
            double stakePerRoundSol,
            double usedBudgetSol,
            double netProfitSol,
            double feePaidSol,
            int copiedRounds,
            long startedAtMs
    ) {}

    public record LeaderboardEntry(
            int rank,
            String walletAddress,
            String handle,
            double balanceSol,
            double winRatePct,
            double netProfitSol,
            int roundsPlayed,
            int streak,
            int copierCount,
            boolean isBot
    ) {}

    public record MarketComment(
            String id,
            String marketId,
            String authorHandle,
            String text,
            long createdAtMs,
            Direction holderDirection,
            double holderStakeSol,
            int likes
    ) {}

    public record UserSession(
            String walletAddress,
            String handle,
            double balanceSol,
            int wins,
            int losses,
            double netProfitSol,
            int streak,
            int bestStreak,
            Instant joinedAt
    ) {}

    public record TokenMarketSnapshot(
            String tokenAddress,
            String symbol,
            String name,
            String imageUrl,
            double priceUsd,
            double liquidityUsd,
            double volume24hUsd,
            double volume1hUsd,
            double change24hPct,
            int buys15m,
            int sells15m,
            String dexName,
            int trendingRank,
            double marketCapUsd,
            double totalSupply,
            double circulatingSupply,
            double lockedSupply,
            String launchedAt,
            String launchPlatform
    ) {}
}
