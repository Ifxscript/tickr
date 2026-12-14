package com.tickr.persistence;

import jakarta.persistence.*;

@Entity
@Table(name = "tickr_combos")
public class ComboBetEntity {
    @Id
    @Column(length = 64)
    public String id;

    @Column(nullable = false, length = 96)
    public String walletAddress;

    public double stakeSol;
    public double totalOdds;
    public double potentialPayoutSol;

    @Column(nullable = false, length = 16)
    public String status; // OPEN, WON, LOST

    public long placedAtEpochMs;

    @Column(length = 128)
    public String txSignature;

    @Column(length = 128)
    public String payoutTxSignature;

    @Column(columnDefinition = "TEXT")
    public String legsJson;

    public ComboBetEntity() {}
}
