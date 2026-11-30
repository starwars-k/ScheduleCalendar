package com.keito.calendar_backend;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface BonusPayRepository extends JpaRepository<BonusPay, Long> {
    List<BonusPay> findByUserIdOrderByBonusDateDesc(Long userId);
    Optional<BonusPay> findByIdAndUserId(Long id, Long userId);
    List<BonusPay> findByJobIdAndUserId(Long jobId, Long userId);
}
