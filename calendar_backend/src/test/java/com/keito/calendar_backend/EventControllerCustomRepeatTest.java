package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertInstanceOf;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import java.time.DayOfWeek;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;

import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;

class EventControllerCustomRepeatTest {

    @Test
    void createsOccurrencesOnlyOnSelectedWeekdaysThroughRepeatEndDate() {
        EventRepository eventRepository = mock(EventRepository.class);
        UserRepository userRepository = mock(UserRepository.class);
        AuthService authService = mock(AuthService.class);
        TodoRepository todoRepository = mock(TodoRepository.class);
        JobRepository jobRepository = mock(JobRepository.class);
        User user = new User("weekday-user", "password");
        user.setId(1L);
        user.setTimezone("UTC");

        when(authService.parseUserIdFromToken("token")).thenReturn(Optional.of(1L));
        when(userRepository.findById(1L)).thenReturn(Optional.of(user));
        when(eventRepository.saveAll(anyList())).thenAnswer(invocation -> invocation.getArgument(0));

        EventController controller = new EventController(
                eventRepository,
                userRepository,
                authService,
                todoRepository,
                jobRepository);
        DailyEvent request = new DailyEvent(
                "Selected weekdays",
                "",
                LocalDateTime.of(2026, 3, 2, 9, 0),
                LocalDateTime.of(2026, 3, 2, 10, 0),
                "Personal",
                false,
                true);
        request.setEventTimezone("UTC");
        request.setStartTimezone("UTC");
        request.setEndTimezone("UTC");
        request.setRepeatType("CUSTOM");
        request.setRepeatDays("MON,SUN");
        request.setEndOn(true);
        request.setRepeatEndOn(LocalDateTime.of(2026, 3, 8, 23, 59));
        request.setNotificationTimes(List.of(0, 5, 15));

        ResponseEntity<?> response = controller.createEvent("Bearer token", request);

        assertEquals(HttpStatus.CREATED, response.getStatusCode());
        List<?> savedOccurrences = assertInstanceOf(List.class, response.getBody());
        assertEquals(2, savedOccurrences.size());
        List<DailyEvent> occurrences = savedOccurrences.stream()
                .map(DailyEvent.class::cast)
                .toList();
        assertEquals(List.of(DayOfWeek.MONDAY, DayOfWeek.SUNDAY),
                occurrences.stream().map(event -> event.getStartTime().getDayOfWeek()).toList());
        assertEquals(List.of("SUN,MON", "SUN,MON"),
                occurrences.stream().map(DailyEvent::getRepeatDays).toList());
        assertEquals(
                List.of(List.of(0, 5, 15), List.of(0, 5, 15)),
                occurrences.stream().map(DailyEvent::getNotificationTimes).toList());
    }

    @Test
    void createsMonthlyDayOccurrencesAndClampsToShortMonths() {
        EventRepository eventRepository = mock(EventRepository.class);
        UserRepository userRepository = mock(UserRepository.class);
        AuthService authService = mock(AuthService.class);
        TodoRepository todoRepository = mock(TodoRepository.class);
        JobRepository jobRepository = mock(JobRepository.class);
        User user = new User("monthly-user", "password");
        user.setId(1L);
        user.setTimezone("UTC");

        when(authService.parseUserIdFromToken("token")).thenReturn(Optional.of(1L));
        when(userRepository.findById(1L)).thenReturn(Optional.of(user));
        when(eventRepository.saveAll(anyList())).thenAnswer(invocation -> invocation.getArgument(0));

        EventController controller = new EventController(
                eventRepository,
                userRepository,
                authService,
                todoRepository,
                jobRepository);
        DailyEvent request = repeatingEvent(
                LocalDateTime.of(2026, 1, 31, 9, 0),
                LocalDateTime.of(2026, 1, 31, 10, 0));
        request.setCustomRepeatFrequency("MONTHLY");
        request.setCustomRepeatInterval(1);
        request.setCustomRepeatMonthDays("31");
        request.setRepeatEndOn(LocalDateTime.of(2026, 3, 31, 23, 59));
        request.setEventTimezone("America/New_York");
        request.setStartTimezone("America/New_York");
        request.setEndTimezone("America/New_York");
        request.setEventType("Job");
        request.setBreakMinutes(30);
        request.setAllowanceType("OTHER");
        request.setAllowanceAmount(23.0);
        request.setAllowanceEntries(List.of(
                new DailyEventAllowance("Meal", 8.0),
                new DailyEventAllowance("Travel", 15.0)));
        request.setShiftSalary(100.0);

        ResponseEntity<?> response = controller.createEvent("Bearer token", request);

        assertEquals(HttpStatus.CREATED, response.getStatusCode());
        List<?> savedOccurrences = assertInstanceOf(List.class, response.getBody());
        List<DailyEvent> occurrences = savedOccurrences.stream()
                .map(DailyEvent.class::cast)
                .toList();
        assertEquals(
                List.of(
                        LocalDateTime.of(2026, 1, 31, 14, 0),
                        LocalDateTime.of(2026, 2, 28, 14, 0),
                        LocalDateTime.of(2026, 3, 31, 13, 0)),
                occurrences.stream().map(DailyEvent::getStartTime).toList());
        assertTrue(occurrences.stream().allMatch(DailyEvent::getIsAllDay));
        assertTrue(occurrences.stream().allMatch(event -> !event.getIsTodo()));
        assertTrue(occurrences.stream().allMatch(event -> event.getBreakMinutes() == 30));
        assertTrue(occurrences.stream().allMatch(event -> "OTHER".equals(event.getAllowanceType())));
        assertTrue(occurrences.stream().allMatch(event -> event.getAllowanceEntries().size() == 2));
        assertEquals(
                List.of("Meal", "Travel"),
                occurrences.get(0).getAllowanceEntries().stream()
                        .map(DailyEventAllowance::getName)
                        .toList());
        assertTrue(occurrences.stream().allMatch(event -> event.getShiftSalary() == 100.0));
        assertTrue(occurrences.stream().allMatch(event -> "America/New_York".equals(event.getStartTimezone())));
        assertEquals("MONTHLY", occurrences.get(1).getCustomRepeatFrequency());
        assertEquals(1, occurrences.get(1).getCustomRepeatInterval());
        assertEquals("31", occurrences.get(1).getCustomRepeatMonthDays());
    }

    @Test
    void createsYearlyOccurrencesForSelectedMonthsAndClampsLeapDays() {
        EventRepository eventRepository = mock(EventRepository.class);
        UserRepository userRepository = mock(UserRepository.class);
        AuthService authService = mock(AuthService.class);
        TodoRepository todoRepository = mock(TodoRepository.class);
        JobRepository jobRepository = mock(JobRepository.class);
        User user = new User("yearly-user", "password");
        user.setId(1L);
        user.setTimezone("UTC");

        when(authService.parseUserIdFromToken("token")).thenReturn(Optional.of(1L));
        when(userRepository.findById(1L)).thenReturn(Optional.of(user));
        when(eventRepository.saveAll(anyList())).thenAnswer(invocation -> invocation.getArgument(0));

        EventController controller = new EventController(
                eventRepository,
                userRepository,
                authService,
                todoRepository,
                jobRepository);
        DailyEvent request = repeatingEvent(
                LocalDateTime.of(2026, 1, 31, 9, 0),
                LocalDateTime.of(2026, 1, 31, 10, 0));
        request.setCustomRepeatFrequency("YEARLY");
        request.setCustomRepeatInterval(2);
        request.setCustomRepeatMonths("2,3");
        request.setRepeatEndOn(LocalDateTime.of(2028, 3, 31, 23, 59));

        ResponseEntity<?> response = controller.createEvent("Bearer token", request);

        assertEquals(HttpStatus.CREATED, response.getStatusCode());
        List<?> savedOccurrences = assertInstanceOf(List.class, response.getBody());
        List<DailyEvent> occurrences = savedOccurrences.stream()
                .map(DailyEvent.class::cast)
                .toList();
        assertEquals(
                List.of(
                        LocalDateTime.of(2026, 2, 28, 9, 0),
                        LocalDateTime.of(2026, 3, 31, 9, 0),
                        LocalDateTime.of(2028, 2, 29, 9, 0),
                        LocalDateTime.of(2028, 3, 31, 9, 0)),
                occurrences.stream().map(DailyEvent::getStartTime).toList());
    }

    @Test
    void createsNthWeekdayOccurrencesForMonthlyCustomRepeat() {
        EventRepository eventRepository = mock(EventRepository.class);
        UserRepository userRepository = mock(UserRepository.class);
        AuthService authService = mock(AuthService.class);
        TodoRepository todoRepository = mock(TodoRepository.class);
        JobRepository jobRepository = mock(JobRepository.class);
        User user = new User("weekday-monthly-user", "password");
        user.setId(1L);
        user.setTimezone("UTC");

        when(authService.parseUserIdFromToken("token")).thenReturn(Optional.of(1L));
        when(userRepository.findById(1L)).thenReturn(Optional.of(user));
        when(eventRepository.saveAll(anyList())).thenAnswer(invocation -> invocation.getArgument(0));

        EventController controller = new EventController(
                eventRepository,
                userRepository,
                authService,
                todoRepository,
                jobRepository);
        DailyEvent request = repeatingEvent(
                LocalDateTime.of(2026, 6, 1, 9, 0),
                LocalDateTime.of(2026, 6, 1, 10, 0));
        request.setCustomRepeatFrequency("MONTHLY");
        request.setCustomRepeatInterval(3);
        request.setCustomRepeatWeekOfMonth(2);
        request.setCustomRepeatWeekday("SAT");
        request.setRepeatEndOn(LocalDateTime.of(2026, 9, 30, 23, 59));

        ResponseEntity<?> response = controller.createEvent("Bearer token", request);

        assertEquals(HttpStatus.CREATED, response.getStatusCode());
        List<?> savedOccurrences = assertInstanceOf(List.class, response.getBody());
        List<DailyEvent> occurrences = savedOccurrences.stream()
                .map(DailyEvent.class::cast)
                .toList();
        assertEquals(
                List.of(
                        LocalDateTime.of(2026, 6, 13, 9, 0),
                        LocalDateTime.of(2026, 9, 12, 9, 0)),
                occurrences.stream().map(DailyEvent::getStartTime).toList());
    }

    @Test
    void createsCustomDailyOccurrencesAtTheSelectedInterval() {
        EventRepository eventRepository = mock(EventRepository.class);
        UserRepository userRepository = mock(UserRepository.class);
        AuthService authService = mock(AuthService.class);
        TodoRepository todoRepository = mock(TodoRepository.class);
        JobRepository jobRepository = mock(JobRepository.class);
        User user = new User("daily-user", "password");
        user.setId(1L);
        user.setTimezone("UTC");

        when(authService.parseUserIdFromToken("token")).thenReturn(Optional.of(1L));
        when(userRepository.findById(1L)).thenReturn(Optional.of(user));
        when(eventRepository.saveAll(anyList())).thenAnswer(invocation -> invocation.getArgument(0));

        EventController controller = new EventController(
                eventRepository,
                userRepository,
                authService,
                todoRepository,
                jobRepository);
        DailyEvent request = repeatingEvent(
                LocalDateTime.of(2026, 3, 1, 9, 0),
                LocalDateTime.of(2026, 3, 1, 10, 0));
        request.setCustomRepeatFrequency("DAILY");
        request.setCustomRepeatInterval(2);
        request.setRepeatEndOn(LocalDateTime.of(2026, 3, 6, 23, 59));

        ResponseEntity<?> response = controller.createEvent("Bearer token", request);

        assertEquals(HttpStatus.CREATED, response.getStatusCode());
        List<?> savedOccurrences = assertInstanceOf(List.class, response.getBody());
        List<DailyEvent> occurrences = savedOccurrences.stream()
                .map(DailyEvent.class::cast)
                .toList();
        assertEquals(
                List.of(
                        LocalDateTime.of(2026, 3, 1, 9, 0),
                        LocalDateTime.of(2026, 3, 3, 9, 0),
                        LocalDateTime.of(2026, 3, 5, 9, 0)),
                occurrences.stream().map(DailyEvent::getStartTime).toList());
    }

    @Test
    void createsSelectedWeekdaysEveryCustomNumberOfWeeks() {
        EventRepository eventRepository = mock(EventRepository.class);
        UserRepository userRepository = mock(UserRepository.class);
        AuthService authService = mock(AuthService.class);
        TodoRepository todoRepository = mock(TodoRepository.class);
        JobRepository jobRepository = mock(JobRepository.class);
        User user = new User("weekly-user", "password");
        user.setId(1L);
        user.setTimezone("UTC");

        when(authService.parseUserIdFromToken("token")).thenReturn(Optional.of(1L));
        when(userRepository.findById(1L)).thenReturn(Optional.of(user));
        when(eventRepository.saveAll(anyList())).thenAnswer(invocation -> invocation.getArgument(0));

        EventController controller = new EventController(
                eventRepository,
                userRepository,
                authService,
                todoRepository,
                jobRepository);
        DailyEvent request = repeatingEvent(
                LocalDateTime.of(2026, 3, 2, 9, 0),
                LocalDateTime.of(2026, 3, 2, 10, 0));
        request.setCustomRepeatFrequency("WEEKLY");
        request.setCustomRepeatInterval(2);
        request.setRepeatDays("MON,WED");
        request.setRepeatEndOn(LocalDateTime.of(2026, 3, 20, 23, 59));

        ResponseEntity<?> response = controller.createEvent("Bearer token", request);

        assertEquals(HttpStatus.CREATED, response.getStatusCode());
        List<?> savedOccurrences = assertInstanceOf(List.class, response.getBody());
        List<DailyEvent> occurrences = savedOccurrences.stream()
                .map(DailyEvent.class::cast)
                .toList();
        assertEquals(
                List.of(
                        LocalDateTime.of(2026, 3, 2, 9, 0),
                        LocalDateTime.of(2026, 3, 4, 9, 0),
                        LocalDateTime.of(2026, 3, 16, 9, 0),
                        LocalDateTime.of(2026, 3, 18, 9, 0)),
                occurrences.stream().map(DailyEvent::getStartTime).toList());
    }

    @Test
    void rejectsIntervalsOutsideTheCustomFrequencyBounds() {
        EventRepository eventRepository = mock(EventRepository.class);
        UserRepository userRepository = mock(UserRepository.class);
        AuthService authService = mock(AuthService.class);
        TodoRepository todoRepository = mock(TodoRepository.class);
        JobRepository jobRepository = mock(JobRepository.class);
        User user = new User("invalid-user", "password");
        user.setId(1L);

        when(authService.parseUserIdFromToken("token")).thenReturn(Optional.of(1L));
        when(userRepository.findById(1L)).thenReturn(Optional.of(user));

        EventController controller = new EventController(
                eventRepository,
                userRepository,
                authService,
                todoRepository,
                jobRepository);
        DailyEvent request = repeatingEvent(
                LocalDateTime.of(2026, 3, 2, 9, 0),
                LocalDateTime.of(2026, 3, 2, 10, 0));
        request.setCustomRepeatFrequency("MONTHLY");
        request.setCustomRepeatInterval(13);
        request.setCustomRepeatMonthDays("14,23");

        ResponseEntity<?> response = controller.createEvent("Bearer token", request);

        assertEquals(HttpStatus.BAD_REQUEST, response.getStatusCode());
    }

    @Test
    void regeneratesUpdatedCustomSeriesWithStructuredRepeatFields() {
        EventRepository eventRepository = mock(EventRepository.class);
        UserRepository userRepository = mock(UserRepository.class);
        AuthService authService = mock(AuthService.class);
        TodoRepository todoRepository = mock(TodoRepository.class);
        JobRepository jobRepository = mock(JobRepository.class);
        User user = new User("update-user", "password");
        user.setId(1L);
        user.setTimezone("UTC");
        DailyEvent existing = repeatingEvent(
                LocalDateTime.of(2026, 3, 1, 9, 0),
                LocalDateTime.of(2026, 3, 1, 10, 0));
        existing.setId(1L);
        existing.setUserId(1L);
        existing.setSeriesId("existing-series");

        when(authService.parseUserIdFromToken("token")).thenReturn(Optional.of(1L));
        when(userRepository.findById(1L)).thenReturn(Optional.of(user));
        when(eventRepository.findById(1L)).thenReturn(Optional.of(existing));
        when(eventRepository.findBySeriesIdAndUserId("existing-series", 1L))
                .thenReturn(List.of(existing));
        when(eventRepository.save(org.mockito.ArgumentMatchers.any(DailyEvent.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));
        List<DailyEvent> generated = new ArrayList<>();
        when(eventRepository.saveAll(anyList())).thenAnswer(invocation -> {
            List<DailyEvent> occurrences = invocation.getArgument(0);
            generated.addAll(occurrences);
            return occurrences;
        });

        EventController controller = new EventController(
                eventRepository,
                userRepository,
                authService,
                todoRepository,
                jobRepository);
        DailyEvent update = repeatingEvent(
                LocalDateTime.of(2026, 3, 1, 9, 0),
                LocalDateTime.of(2026, 3, 1, 10, 0));
        update.setCustomRepeatFrequency("DAILY");
        update.setCustomRepeatInterval(2);
        update.setRepeatEndOn(LocalDateTime.of(2026, 3, 6, 23, 59));

        ResponseEntity<?> response = controller.updateEvent("Bearer token", 1L, update);

        assertEquals(HttpStatus.OK, response.getStatusCode());
        assertEquals(
                List.of(
                        LocalDateTime.of(2026, 3, 3, 9, 0),
                        LocalDateTime.of(2026, 3, 5, 9, 0)),
                generated.stream().map(DailyEvent::getStartTime).toList());
        assertTrue(generated.stream().allMatch(event -> "DAILY".equals(event.getCustomRepeatFrequency())));
        assertTrue(generated.stream().allMatch(event -> event.getCustomRepeatInterval() == 2));
    }

    private DailyEvent repeatingEvent(LocalDateTime start, LocalDateTime end) {
        DailyEvent event = new DailyEvent(
                "Repeat",
                "",
                start,
                end,
                "Personal",
                true,
                true);
        event.setEventTimezone("UTC");
        event.setStartTimezone("UTC");
        event.setEndTimezone("UTC");
        event.setRepeatType("CUSTOM");
        event.setEndOn(true);
        return event;
    }
}
