package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertInstanceOf;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import java.time.DayOfWeek;
import java.time.LocalDateTime;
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
    }
}
