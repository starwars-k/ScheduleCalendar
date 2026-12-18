package com.keito.calendar_backend;

import java.util.List;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.transaction.annotation.Transactional;

public interface SecurityAlertRepository extends JpaRepository<SecurityAlert, Long> {
    List<SecurityAlert> findAllByOrderByCreatedAtDescIdDesc(Pageable pageable);
    List<SecurityAlert> findByReadFalseOrderByCreatedAtDescIdDesc(Pageable pageable);
    long countByReadFalse();

    @Modifying
    @Transactional
    @Query("UPDATE SecurityAlert a SET a.read = true WHERE a.read = false")
    int markAllRead();

    @Modifying
    @Transactional
    @Query("DELETE FROM SecurityAlert a WHERE a.id = :id AND a.read = true")
    int deleteReadById(@Param("id") Long id);

    @Modifying
    @Transactional
    @Query("DELETE FROM SecurityAlert a WHERE a.read = true")
    int deleteAllRead();
}
