package com.keito.calendar_backend;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.transaction.annotation.Transactional;
import java.util.List;
import java.util.Optional;

public interface UserEventTypeRepository extends JpaRepository<UserEventType, Long> {
    List<UserEventType> findByUserIdOrderBySortOrderAscIdAsc(Long userId);
    Optional<UserEventType> findByIdAndUserId(Long id, Long userId);
    Optional<UserEventType> findByUserIdAndTypeKey(Long userId, String typeKey);
    @Transactional
    void deleteByUserId(Long userId);
}
