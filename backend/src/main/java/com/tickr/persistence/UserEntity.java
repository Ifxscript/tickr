package com.tickr.persistence;

import jakarta.persistence.*;

@Entity
@Table(name = "tickr_users")
public class UserEntity {
    @Id
    @Column(length = 96)
    public String walletAddress;

    @Column(nullable = false, length = 64)
    public String handle;

    @Column(length = 128)
    public String email;

    @Column(length = 96)
    public String privyUserId;

    @Column(length = 96)
    public String privyWalletId;

    public double balanceSol;
    public int wins;
    public int losses;
    public double netProfitSol;
    public int streak;
    public int bestStreak;
    public long joinedAtEpochMs;

    @Column(columnDefinition = "boolean default false")
    public boolean isBot = false;

    public UserEntity() {}

    public UserEntity(
            String walletAddress,
            String handle,
            double balanceSol,
            int wins,
            int losses,
            double netProfitSol,
            int streak,
            int bestStreak,
            long joinedAtEpochMs
    ) {
        this.walletAddress = walletAddress;
        this.handle = handle;
        this.balanceSol = balanceSol;
        this.wins = wins;
        this.losses = losses;
        this.netProfitSol = netProfitSol;
        this.streak = streak;
        this.bestStreak = bestStreak;
        this.joinedAtEpochMs = joinedAtEpochMs;
    }
}
