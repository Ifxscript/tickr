package com.tickr.persistence;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;

public interface OnchainTxRepository extends JpaRepository<OnchainTxEntity, String> {
    List<OnchainTxEntity> findTop50ByWalletAddressOrderByTimestampEpochMsDesc(String walletAddress);
}
