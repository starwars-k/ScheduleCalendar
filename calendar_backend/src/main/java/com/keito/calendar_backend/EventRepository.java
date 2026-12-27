package com.keito.calendar_backend;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.data.jpa.repository.Modifying;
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

    long countByUserIdAndEventTypeIgnoreCase(Long userId, String eventType);

    @Query("SELECT DISTINCT e.eventType FROM DailyEvent e WHERE e.userId = :userId AND e.eventType IS NOT NULL")
    List<String> findDistinctEventTypesByUserId(@Param("userId") Long userId);

    @Modifying
    @Transactional
    @Query("UPDATE DailyEvent e SET e.eventType = :newType WHERE e.userId = :userId AND LOWER(e.eventType) = LOWER(:oldType)")
    int renameEventTypeForUser(@Param("userId") Long userId, @Param("oldType") String oldType, @Param("newType") String newType);

    @Modifying
    @Transactional
    @Query("UPDATE DailyEvent e SET e.eventType = 'Personal' WHERE e.userId = :userId AND e.eventType IS NOT NULL AND e.eventType NOT IN ('Task', 'Job', 'Birthday', 'Class', 'Personal', 'Holiday', 'Seasonal')")
    int resetCustomEventTypesToPersonal(@Param("userId") Long userId);
}
