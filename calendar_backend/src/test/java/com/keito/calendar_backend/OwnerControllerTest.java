package com.keito.calendar_backend;

import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

class OwnerControllerTest {
    @Test
    void ownerStatsRouteRequiresBearerAndReturnsOwnerChartShape() throws Exception {
        OwnerUserStatsService statsService = mock(OwnerUserStatsService.class);
        when(statsService.getStats("monthly")).thenReturn(Map.of(
                "total_users", 42L,
                "recent_growth", 6L,
                "labels", List.of("Jun", "Jul"),
                "counts", List.of(3L, 6L)));
        OwnerController controller = new OwnerController(
                statsService,
                mock(OwnerInquiryService.class),
                mock(TriageSettingsService.class),
                mock(OwnerTriageAiService.class));
        MockMvc mockMvc = MockMvcBuilders.standaloneSetup(controller)
                .addFilters(new OwnerAuthFilter("owner-token"))
                .build();

        mockMvc.perform(get("/api/owner/users/stats").param("period", "monthly"))
                .andExpect(status().isUnauthorized());
        mockMvc.perform(get("/api/owner/users/stats")
                        .param("period", "monthly")
                        .header("Authorization", "Bearer owner-token"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.total_users").value(42))
                .andExpect(jsonPath("$.recent_growth").value(6))
                .andExpect(jsonPath("$.labels[0]").value("Jun"))
                .andExpect(jsonPath("$.counts[1]").value(6));
    }
}
