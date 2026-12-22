package com.keito.calendar_backend;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.transaction.annotation.Transactional;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;
//import org.springframework.stereotype.Repository;

//@Repository
public interface EventRepository extends JpaRepository<DailyEvent, Long> {
    List<DailyEvent> findByUserId(Long userId);
    void deleteByUserId(Long userId);

    Optional<DailyEvent> findByIdAndUserId(Long id, Long userId);

    @Transactional
    void deleteBySeriesIdAndStartTimeGreaterThanEqualAndUserId(String seriesId, LocalDateTime startTime, Long userId);

    List<DailyEvent> findBySeriesIdAndUserId(String seriesId, Long userId);
    List<DailyEvent> findByJobIdAndUserId(Long jobId, Long userId);

    List<DailyEvent> findByIsNotificationEnabledTrueAndNotifiedAtIsNull();
    @Query("""
            SELECT event FROM DailyEvent event
            WHERE event.isNotificationEnabled = true
              AND event.notifiedAt IS NULL
              AND (
                    (event.isTodo = true AND event.endTime BETWEEN :windowStart AND :windowEnd)
                    OR (event.isTodo IS NULL AND event.startTime BETWEEN :windowStart AND :windowEnd)
                    OR (event.isTodo = false AND event.startTime BETWEEN :windowStart AND :windowEnd)
              )
            """)
    List<DailyEvent> findNotificationCandidatesInWindow(
            @Param("windowStart") LocalDateTime windowStart,
            @Param("windowEnd") LocalDateTime windowEnd);
    @Transactional 
    void deleteByUserIdAndSeriesIdIsNullAndDescriptionIn(Long userId, List<String> descriptions);

    @Transactional
    void deleteByUserIdIsNull();
}
