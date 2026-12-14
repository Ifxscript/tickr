package com.tickr.persistence;

import jakarta.persistence.*;

@Entity
@Table(name = "tickr_onchain_txs")
public class OnchainTxEntity {
    @Id
    @Column(length = 128)
    public String signature;

    @Column(nullable = false, length = 96)
    public String walletAddress;

    @Column(nullable = false, length = 32)
    public String txType;

    public double amountSol;

    @Column(length = 256)
    public String summary;

    public long timestampEpochMs;
    public boolean confirmedOnDevnet;

    public OnchainTxEntity() {}
}
