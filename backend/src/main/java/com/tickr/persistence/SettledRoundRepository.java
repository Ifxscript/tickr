package com.tickr.persistence;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.List;

public interface SettledRoundRepository extends JpaRepository<SettledRoundEntity, String> {
    List<SettledRoundEntity> findTop50ByOrderBySettledAtEpochMsDesc();
}
