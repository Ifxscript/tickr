package com.tickr.persistence;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;

public interface ComboBetRepository extends JpaRepository<ComboBetEntity, String> {
    List<ComboBetEntity> findByWalletAddressOrderByPlacedAtEpochMsDesc(String walletAddress);
}
