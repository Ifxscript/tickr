package com.tickr.persistence;

import jakarta.persistence.*;

@Entity
@Table(name = "tickr_bets")
public class BetEntity {
    @Id
    @Column(length = 64)
    public String id;

    @Column(nullable = false, length = 96)
    public String walletAddress;

    @Column(nullable = false, length = 64)
    public String marketId;

    @Column(nullable = false, length = 32)
    public String symbol;

    public int roundId;

    @Column(length = 16)
    public String timeframeLabel;

    @Column(nullable = false, length = 16)
    public String direction;

    public double stakeSol;

    @Column(columnDefinition = "double precision default 1.91")
    public Double lockedOdds = 1.91;

    public double entryPriceUsd;
    public long placedAtEpochMs;

    @Column(length = 128)
    public String txSignature;

    @Column(length = 64)
    public String copiedFromHandle;

    public boolean settled;

    @Column(columnDefinition = "boolean default false")
    public Boolean won = false;

    @Column(columnDefinition = "double precision default 0")
    public Double payoutSol = 0.0;

    public BetEntity() {}
}
