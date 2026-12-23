package com.keito.calendar_backend;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.lang.reflect.Field;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

class WebPushServiceCacheTest {
    private EventRepository eventRepository;
    private PushSubscriptionRepository subscriptionRepository;
    private UserRepository userRepository;
    private WebPushService service;

    @BeforeEach
    void setUp() {
        eventRepository = mock(EventRepository.class);
        subscriptionRepository = mock(PushSubscriptionRepository.class);
        userRepository = mock(UserRepository.class);
        service = new WebPushService(
                eventRepository,
                subscriptionRepository,
                userRepository,
                new ObjectMapper(),
                "public-key",
                "private-key",
                "mailto:test@example.com");
    }

    @Test
    void consecutiveTicksReloadOnlyOnceWithoutChanges() {
        when(subscriptionRepository.count()).thenReturn(1L);
        when(eventRepository.findNotificationCandidatesInWindow(any(), any())).thenReturn(List.of());

        service.sendDueNotifications();
        service.sendDueNotifications();
        service.sendDueNotifications();

        verify(subscriptionRepository, times(1)).count();
        verify(eventRepository, times(1)).findNotificationCandidatesInWindow(any(), any());
    }

    @Test
    void markDirtyReloadsOnceOnNextTickThenUsesMemory() {
        when(subscriptionRepository.count()).thenReturn(1L);
        when(eventRepository.findNotificationCandidatesInWindow(any(), any())).thenReturn(List.of());

        service.sendDueNotifications();
        service.markDirty();
        service.sendDueNotifications();
        service.sendDueNotifications();

        verify(subscriptionRepository, times(2)).count();
        verify(eventRepository, times(2)).findNotificationCandidatesInWindow(any(), any());
    }

    @Test
    void keepsTwentyDayReminderInCacheWithinDbWindow() throws Exception {
        DailyEvent event = new DailyEvent();
        event.setId(100L);
        event.setUserId(7L);
        event.setTitle("Twenty day reminder");
        event.setStartTime(LocalDateTime.now(ZoneOffset.UTC).plusDays(20));
        event.setIsNotificationEnabled(true);
        event.setNotificationTimes(List.of(20 * 24 * 60));

        User user = new User("cache-user", "password");
        user.setId(7L);
        user.setEnableNotifications(true);
        user.setTimezone("UTC");

        when(subscriptionRepository.count()).thenReturn(1L);
        when(eventRepository.findNotificationCandidatesInWindow(any(), any())).thenReturn(List.of(event));
        when(userRepository.findAllById(any())).thenReturn(List.of(user));
        when(subscriptionRepository.findByUserId(7L)).thenReturn(List.of());

        service.sendDueNotifications();

        Field cacheField = WebPushService.class.getDeclaredField("notificationCache");
        cacheField.setAccessible(true);
        Object cache = cacheField.get(service);
        java.lang.reflect.Method eventsMethod = cache.getClass().getDeclaredMethod("events");
        eventsMethod.setAccessible(true);
        List<?> events = (List<?>) eventsMethod.invoke(cache);
        assertEquals(1, events.size());
        assertTrue(events.toString().contains("Twenty day reminder"));
    }

    @Test
    void noSubscriptionsStopsEventAndUserQueriesUntilDirty() {
        when(subscriptionRepository.count()).thenReturn(0L);

        service.sendDueNotifications();
        service.sendDueNotifications();
        verify(subscriptionRepository, times(1)).count();
        verify(eventRepository, never()).findNotificationCandidatesInWindow(any(), any());
        verify(userRepository, never()).findAllById(any());

        service.markDirty();
        service.sendDueNotifications();
        verify(subscriptionRepository, times(2)).count();
        verify(eventRepository, never()).findNotificationCandidatesInWindow(any(), any());
        verify(userRepository, never()).findAllById(any());
    }
}
