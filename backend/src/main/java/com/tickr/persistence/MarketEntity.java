package com.tickr.persistence;

import jakarta.persistence.*;

@Entity
@Table(name = "tickr_markets")
public class MarketEntity {
    @Id
    @Column(length = 96)
    public String id;

    @Column(nullable = false, length = 32)
    public String symbol;

    @Column(length = 128)
    public String name;

    @Column(length = 128)
    public String tokenAddress;

    @Column(length = 512)
    public String imageUrl;

    @Column(length = 32)
    public String opponentSymbol;

    @Column(length = 512)
    public String opponentImageUrl;

    @Column(length = 32)
    public String dexName;

    public double liquidityUsd;
    public double volume24hUsd;
    public double volume1hUsd;
    public double volumeTargetUsd;
    public double change24hPct;
    @Column(columnDefinition = "double precision default 0")
    public double marketCapUsd;

    @Column(columnDefinition = "double precision default 0")
    public double totalSupply;

    @Column(columnDefinition = "double precision default 0")
    public double circulatingSupply;

    @Column(columnDefinition = "double precision default 0")
    public double lockedSupply;

    @Column(length = 48)
    public String launchedAt;

    @Column(length = 48)
    public String launchPlatform;
    public int buys15m;
    public int sells15m;
    public int trendingRank;

    @Column(length = 16)
    public String tier;

    @Column(nullable = false, length = 16)
    public String kind;

    @Column(length = 160)
    public String title;

    @Column(length = 32)
    public String sideALabel;

    @Column(length = 32)
    public String sideBLabel;

    @Column(length = 128)
    public String settlementSource;

    public int roundId;

    @Column(length = 16)
    public String timeframeLabel;

    public int durationSeconds;
    public int twapWindowSeconds;
    public double startPriceUsd;
    public double currentPriceUsd;
    public double targetPriceUsd;
    public int secondsRemaining;
    public double upPoolSol;
    public double downPoolSol;
    public boolean liveCoinGeckoBacked;

    public MarketEntity() {}
}
