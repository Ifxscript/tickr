package com.tickr.persistence;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;

public interface MarketCommentRepository extends JpaRepository<MarketCommentEntity, String> {
    List<MarketCommentEntity> findByMarketIdOrderByCreatedAtEpochMsDesc(String marketId);
}
