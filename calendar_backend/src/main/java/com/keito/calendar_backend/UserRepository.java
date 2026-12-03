package com.keito.calendar_backend;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

public interface UserRepository extends JpaRepository<User, Long> {
    Optional<User> findByUsername(String username);
    boolean existsByUsername(String username);
    Optional<User> findByEmail(String email);
    boolean existsByEmail(String email);

    @Query(value = """
            SELECT CAST(created_at AS date), COUNT(*)
            FROM users
            WHERE created_at >= :startDate
            GROUP BY CAST(created_at AS date)
            ORDER BY CAST(created_at AS date)
            """, nativeQuery = true)
    List<Object[]> countSignupsByDaySince(@Param("startDate") LocalDate startDate);

    @Query(value = """
            SELECT CAST(date_trunc('month', created_at) AS date), COUNT(*)
            FROM users
            WHERE created_at >= :startDate
            GROUP BY date_trunc('month', created_at)
            ORDER BY date_trunc('month', created_at)
            """, nativeQuery = true)
    List<Object[]> countSignupsByMonthSince(@Param("startDate") LocalDate startDate);

    @Query(value = """
            SELECT COUNT(*)
            FROM users
            WHERE created_at IS NULL OR created_at < :startDate
            """, nativeQuery = true)
    long countSignupsBeforeOrWithoutCreatedAt(@Param("startDate") LocalDate startDate);
}
