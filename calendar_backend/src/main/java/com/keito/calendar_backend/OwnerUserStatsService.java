package com.keito.calendar_backend;

import java.time.LocalDate;
import java.time.YearMonth;
import java.time.format.DateTimeFormatter;
import java.util.Locale;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.stereotype.Service;

@Service
public class OwnerUserStatsService {
    private static final DateTimeFormatter DAILY_LABEL = DateTimeFormatter.ofPattern("MMM d", Locale.ENGLISH);
    private static final DateTimeFormatter MONTHLY_LABEL = DateTimeFormatter.ofPattern("MMM", Locale.ENGLISH);
    private final UserRepository userRepository;

    public OwnerUserStatsService(UserRepository userRepository) {
        this.userRepository = userRepository;
    }

    public Map<String, Object> getStats(String period) {
        if (!"daily".equals(period) && !"monthly".equals(period)) {
            throw new IllegalArgumentException("Period must be daily or monthly");
        }
        LocalDate today = LocalDate.now();
        List<String> labels = new ArrayList<>();
        List<Long> counts = new ArrayList<>();
        Map<LocalDate, Long> groupedCounts = readCounts(period, today);
        LocalDate windowStart = "daily".equals(period)
                ? today.minusDays(6)
                : today.withDayOfMonth(1).minusMonths(5);
        long earlierUsers = userRepository.countSignupsBeforeOrWithoutCreatedAt(windowStart);
        if (earlierUsers > 0) {
            labels.add("Earlier");
            counts.add(earlierUsers);
        }
        if ("daily".equals(period)) {
            for (int i = 0; i < 7; i++) {
                LocalDate date = windowStart.plusDays(i);
                labels.add(DAILY_LABEL.format(date));
                counts.add(groupedCounts.getOrDefault(date, 0L));
            }
        } else {
            YearMonth startMonth = YearMonth.from(today).minusMonths(5);
            for (int i = 0; i < 6; i++) {
                YearMonth month = startMonth.plusMonths(i);
                labels.add(MONTHLY_LABEL.format(month));
                counts.add(groupedCounts.getOrDefault(month.atDay(1), 0L));
            }
        }
        return Map.of(
                "total_users", userRepository.count(),
                "recent_growth", counts.get(counts.size() - 1),
                "labels", labels,
                "counts", counts);
    }

    private Map<LocalDate, Long> readCounts(String period, LocalDate today) {
        LocalDate startDate = "daily".equals(period) ? today.minusDays(6) : today.withDayOfMonth(1).minusMonths(5);
        List<Object[]> rows = "daily".equals(period)
                ? userRepository.countSignupsByDaySince(startDate)
                : userRepository.countSignupsByMonthSince(startDate);
        Map<LocalDate, Long> counts = new LinkedHashMap<>();
        for (Object[] row : rows) {
            LocalDate date = row[0] instanceof java.sql.Date sqlDate
                    ? sqlDate.toLocalDate()
                    : (LocalDate) row[0];
            long count = ((Number) row[1]).longValue();
            counts.put(date, count);
        }
        return counts;
    }
}
