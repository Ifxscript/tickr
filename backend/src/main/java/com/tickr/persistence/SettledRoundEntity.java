package com.tickr.persistence;

import jakarta.persistence.*;

@Entity
@Table(name = "tickr_settled_rounds")
public class SettledRoundEntity {
    @Id
    @Column(length = 96)
    public String id;

    @Column(nullable = false, length = 64)
    public String marketId;

    @Column(nullable = false, length = 32)
    public String symbol;

    @Column(length = 32)
    public String dexName;

    public int roundId;

    @Column(length = 16)
    public String timeframeLabel;

    public double startPriceUsd;
    public double settledTwapUsd;

    @Column(nullable = false, length = 16)
    public String winningDirection;

    public double totalPoolSol;
    public double platformFeeSol;
    public long settledAtEpochMs;

    @Column(length = 128)
    public String settlementTxSignature;

    @Column(length = 128)
    public String settlementSource;

    public boolean liveCoinGeckoBacked;

    public SettledRoundEntity() {}
}
