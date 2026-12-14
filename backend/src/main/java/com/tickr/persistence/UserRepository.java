package com.tickr.persistence;

import org.springframework.data.jpa.repository.JpaRepository;
import java.util.Optional;

public interface UserRepository extends JpaRepository<UserEntity, String> {
    Optional<UserEntity> findFirstByEmailIgnoreCase(String email);
    Optional<UserEntity> findFirstByPrivyUserId(String privyUserId);
    Optional<UserEntity> findFirstByHandleIgnoreCaseOrderByBalanceSolDesc(String handle);
}
