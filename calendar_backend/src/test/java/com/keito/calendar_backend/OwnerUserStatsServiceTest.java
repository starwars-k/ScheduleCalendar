package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.time.LocalDate;
import java.util.List;
import org.junit.jupiter.api.Test;

class OwnerUserStatsServiceTest {
    @Test
    void dailyStatsExposeOnlyAggregatedCountsAndTotalUsers() {
        UserRepository repository = mock(UserRepository.class);
        when(repository.count()).thenReturn(4L);
        when(repository.countSignupsByDaySince(org.mockito.ArgumentMatchers.any()))
                .thenReturn(java.util.Collections.singletonList(new Object[] {LocalDate.now(), 3L}));
        when(repository.countSignupsBeforeOrWithoutCreatedAt(org.mockito.ArgumentMatchers.any())).thenReturn(1L);
        OwnerUserStatsService service = new OwnerUserStatsService(repository);

        var result = service.getStats("daily");

        assertEquals(4L, result.get("total_users"));
        assertEquals(3L, result.get("recent_growth"));
        assertEquals("Earlier", ((List<?>) result.get("labels")).get(0));
        assertEquals(8, ((List<?>) result.get("labels")).size());
        assertEquals(4L, ((List<Long>) result.get("counts")).stream().mapToLong(Long::longValue).sum());
        verify(repository).count();
    }

    @Test
    void monthlyStatsUseSixBucketsAndRejectUnknownPeriods() {
        UserRepository repository = mock(UserRepository.class);
        when(repository.count()).thenReturn(0L);
        when(repository.countSignupsByMonthSince(org.mockito.ArgumentMatchers.any())).thenReturn(List.of());
        OwnerUserStatsService service = new OwnerUserStatsService(repository);

        var result = service.getStats("monthly");

        assertEquals(6, ((List<?>) result.get("labels")).size());
        assertEquals(List.of(0L, 0L, 0L, 0L, 0L, 0L), result.get("counts"));
        assertThrows(IllegalArgumentException.class, () -> service.getStats("yearly"));
    }
}
