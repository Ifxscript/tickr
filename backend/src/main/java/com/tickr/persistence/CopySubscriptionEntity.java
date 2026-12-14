package com.tickr.persistence;

import jakarta.persistence.*;

@Entity
@Table(name = "tickr_copy_subscriptions")
public class CopySubscriptionEntity {
    @Id
    @Column(length = 180)
    public String id;

    @Column(nullable = false, length = 96)
    public String walletAddress;

    @Column(nullable = false, length = 64)
    public String predictorHandle;

    public double budgetSol;
    public double stakePerRoundSol;
    public double spentSol;
    public double netPnlSol;
    public double feesPaidSol;
    public int copiedRounds;
    public long startedAtEpochMs;

    public CopySubscriptionEntity() {}
}
