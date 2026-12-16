package com.tickr.persistence;

import jakarta.persistence.*;

@Entity
@Table(name = "tickr_market_comments")
public class MarketCommentEntity {
    @Id
    @Column(length = 64)
    public String id;

    @Column(nullable = false, length = 128)
    public String marketId;

    @Column(nullable = false, length = 64)
    public String authorHandle;

    @Column(nullable = false, length = 512)
    public String text;

    public long createdAtEpochMs;

    @Column(length = 16)
    public String holderDirection;

    public double holderStakeSol;
    public int likes;

    public MarketCommentEntity() {}
}
