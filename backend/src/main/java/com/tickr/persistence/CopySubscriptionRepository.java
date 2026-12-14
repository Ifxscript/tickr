package com.tickr.persistence;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;

public interface CopySubscriptionRepository extends JpaRepository<CopySubscriptionEntity, String> {
    List<CopySubscriptionEntity> findByWalletAddress(String walletAddress);
    void deleteByWalletAddressAndPredictorHandle(String walletAddress, String predictorHandle);
}
