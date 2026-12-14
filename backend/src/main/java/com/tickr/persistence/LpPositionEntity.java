package com.tickr.persistence;

import jakarta.persistence.*;

@Entity
@Table(name = "tickr_lp_positions")
public class LpPositionEntity {
    @Id
    @Column(length = 96)
    public String walletAddress;

    public double shares;
    public double depositedSol;
    public long lastDepositEpochMs;

    public LpPositionEntity() {}
}
