package com.keito.calendar_backend;

import static org.springframework.http.MediaType.APPLICATION_JSON;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

class OwnerControllerTest {
    @Test
    void deleteReadSecurityAlertRoutesReturnRequiredStatuses() throws Exception {
        SecurityAlertRepository repository = mock(SecurityAlertRepository.class);
        SecurityAlert read = new SecurityAlert();
        read.setRead(true);
        read.setId(10L);
        SecurityAlert unread = new SecurityAlert();
        unread.setRead(false);
        unread.setId(11L);
        when(repository.findById(10L)).thenReturn(Optional.of(read));
        when(repository.findById(11L)).thenReturn(Optional.of(unread));
        when(repository.deleteReadById(10L)).thenReturn(1);
        SecurityAlertService service =
                new SecurityAlertService(repository, mock(TriageSettingsRepository.class), mock(AuthService.class));
        OwnerController controller = new OwnerController(
                mock(OwnerUserStatsService.class),
                mock(OwnerInquiryService.class),
                mock(TriageSettingsService.class),
                service);
        MockMvc mockMvc = MockMvcBuilders.standaloneSetup(controller)
                .addFilters(new OwnerAuthFilter("owner-token", service))
                .build();
        String auth = "Bearer owner-token";

        mockMvc.perform(delete("/api/owner/security-alerts/10").header("Authorization", auth))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(10))
                .andExpect(jsonPath("$.deleted").value(true));
        mockMvc.perform(delete("/api/owner/security-alerts/11").header("Authorization", auth))
                .andExpect(status().isConflict());
        mockMvc.perform(delete("/api/owner/security-alerts/12").header("Authorization", auth))
                .andExpect(status().isNotFound());
    }

    @Test
    void deleteAllReadSecurityAlertsReturnsDeletedCount() throws Exception {
        SecurityAlertRepository repository = mock(SecurityAlertRepository.class);
        when(repository.deleteAllRead()).thenReturn(4);
        SecurityAlertService service =
                new SecurityAlertService(repository, mock(TriageSettingsRepository.class), mock(AuthService.class));
        OwnerController controller = new OwnerController(
                mock(OwnerUserStatsService.class),
                mock(OwnerInquiryService.class),
                mock(TriageSettingsService.class),
                service);
        MockMvc mockMvc = MockMvcBuilders.standaloneSetup(controller)
                .addFilters(new OwnerAuthFilter("owner-token", service))
                .build();

        mockMvc.perform(delete("/api/owner/security-alerts/read")
                        .header("Authorization", "Bearer owner-token"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.deletedCount").value(4));
    }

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
                mock(TriageSettingsService.class));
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

    @Test
    void ownerCanReadAndToggleOnlyTheAutoUpdateSetting() throws Exception {
        TriageSettingsRepository repository = mock(TriageSettingsRepository.class);
        AtomicReference<TriageSettings> savedSettings = new AtomicReference<>();
        when(repository.findById(1)).thenAnswer(invocation -> Optional.ofNullable(savedSettings.get()));
        when(repository.save(org.mockito.ArgumentMatchers.any(TriageSettings.class)))
                .thenAnswer(invocation -> {
                    TriageSettings settings = invocation.getArgument(0);
                    savedSettings.set(settings);
                    return settings;
                });
        TriageSettingsService settingsService = new TriageSettingsService(repository);
        OwnerController controller = new OwnerController(
                mock(OwnerUserStatsService.class),
                mock(OwnerInquiryService.class),
                settingsService);
        MockMvc mockMvc = MockMvcBuilders.standaloneSetup(controller)
                .addFilters(new OwnerAuthFilter("owner-token"))
                .build();
        String ownerAuth = "Bearer owner-token";

        mockMvc.perform(get("/api/owner/triage-settings").header("Authorization", ownerAuth))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(1))
                .andExpect(jsonPath("$.autoUpdateEnabled").value(false))
                .andExpect(jsonPath("$.allow_ui_change").doesNotExist());
        mockMvc.perform(put("/api/owner/triage-settings")
                        .header("Authorization", ownerAuth)
                        .contentType(APPLICATION_JSON)
                        .content("{\"autoUpdateEnabled\":false}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.autoUpdateEnabled").value(false));
        mockMvc.perform(put("/api/owner/triage-settings")
                        .header("Authorization", ownerAuth)
                        .contentType(APPLICATION_JSON)
                        .content("{\"autoUpdateEnabled\":true}"))
                .andExpect(status().isBadRequest());
    }
}
