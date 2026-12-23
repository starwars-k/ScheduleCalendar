package com.keito.calendar_backend;

import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

@RestController
@RequestMapping("/api/holidays")
public class HolidayController {
    private final JdbcTemplate jdbcTemplate;

    public HolidayController(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    @GetMapping
    @Transactional(readOnly = true)
    public ResponseEntity<?> getHolidays(
            @RequestParam("year") int year,
            @RequestParam("countries") String countries
    ) {
        List<String> normalizedCountries = Arrays.stream(countries.split(","))
                .map(String::trim)
                .filter(value -> !value.isEmpty())
                .map(String::toUpperCase)
                .distinct()
                .sorted()
                .toList();
        if (normalizedCountries.isEmpty()) {
            return ResponseEntity.ok(List.of());
        }

        String placeholders = String.join(", ", normalizedCountries.stream()
                .map(value -> "?")
                .toList());
        String sql = """
                SELECT country_code, holiday_date, name_en, name_ja
                FROM public_holidays
                WHERE country_code IN (%s)
                  AND holiday_date >= ?::date
                  AND holiday_date < ?::date
                ORDER BY holiday_date, country_code
                """.formatted(placeholders);

        List<Object> args = new ArrayList<>(normalizedCountries);
        args.add(LocalDate.of(year, 1, 1));
        args.add(LocalDate.of(year + 1, 1, 1));

        List<Map<String, Object>> holidays = jdbcTemplate.query(sql, (rs, rowNum) -> {
            Map<String, Object> holiday = new LinkedHashMap<>();
            holiday.put("country_code", rs.getString("country_code"));
            holiday.put("holiday_date", rs.getDate("holiday_date").toLocalDate().toString());
            holiday.put("name_en", rs.getString("name_en"));
            holiday.put("name_ja", rs.getString("name_ja"));
            return holiday;
        }, args.toArray());
        return ResponseEntity.ok(holidays);
    }
}
