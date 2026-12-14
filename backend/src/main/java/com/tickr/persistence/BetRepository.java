package com.tickr.persistence;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;

public interface BetRepository extends JpaRepository<BetEntity, String> {
    List<BetEntity> findBySettledFalseOrderByPlacedAtEpochMsDesc();
    List<BetEntity> findByWalletAddressAndSettledFalseOrderByPlacedAtEpochMsDesc(String walletAddress);
    List<BetEntity> findTop50ByWalletAddressAndSettledTrueOrderByPlacedAtEpochMsDesc(String walletAddress);
}
