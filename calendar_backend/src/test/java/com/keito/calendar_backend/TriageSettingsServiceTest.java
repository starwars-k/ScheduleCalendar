package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

class TriageSettingsServiceTest {
    private final ObjectMapper objectMapper = new ObjectMapper();

    @Test
    void defaultSettingsDisableAutomaticUpdates() {
        TriageSettings settings = new TriageSettings();

        assertEquals(1, settings.getId());
        assertFalse(settings.isAutoUpdateEnabled());
    }

    @Test
    void updateChangesOnlyAutoUpdateSwitchAndReturnsOnlyActiveSettings() throws Exception {
        TriageSettingsRepository repository = mock(TriageSettingsRepository.class);
        when(repository.findById(1)).thenReturn(Optional.empty());
        when(repository.save(org.mockito.ArgumentMatchers.any(TriageSettings.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));
        TriageSettingsService service = new TriageSettingsService(repository);

        var response = service.update(objectMapper.readTree("""
                {
                  "autoUpdateEnabled": false,
          "allow_bug_report": true
                }
                """));

        assertEquals(1, response.get("id"));
        assertEquals(false, response.get("autoUpdateEnabled"));
        assertEquals(false, response.get("securityAlertsEnabled"));
        assertEquals("", response.get("securityAlertEmail"));
        assertEquals(4, response.size());
        ArgumentCaptor<TriageSettings> savedSettings = ArgumentCaptor.forClass(TriageSettings.class);
        verify(repository, org.mockito.Mockito.atLeastOnce()).save(savedSettings.capture());
        assertFalse(savedSettings.getValue().isAutoUpdateEnabled());
    }

    @Test
    void legacyColumnNameForSwitchRemainsAccepted() throws Exception {
        TriageSettingsRepository repository = mock(TriageSettingsRepository.class);
        TriageSettings settings = new TriageSettings();
        when(repository.findById(1)).thenReturn(Optional.of(settings));
        when(repository.save(org.mockito.ArgumentMatchers.any(TriageSettings.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));
        TriageSettingsService service = new TriageSettingsService(repository);

        var response = service.update(objectMapper.readTree("{\"auto_update_enabled\":false}"));

        assertEquals(false, response.get("autoUpdateEnabled"));
        assertFalse(settings.isAutoUpdateEnabled());
    }

    @Test
    void invalidPayloadsAndSwitchValuesAreRejected() throws Exception {
        TriageSettingsRepository repository = mock(TriageSettingsRepository.class);
        when(repository.findById(1)).thenReturn(Optional.of(new TriageSettings()));
        TriageSettingsService service = new TriageSettingsService(repository);

        assertThrows(IllegalArgumentException.class, () -> service.update(null));
        assertThrows(IllegalArgumentException.class, () -> service.update(
                objectMapper.readTree("{\"autoUpdateEnabled\":\"false\"}")));
        assertThrows(org.springframework.web.server.ResponseStatusException.class, () -> service.update(
                objectMapper.readTree("{\"autoUpdateEnabled\":true}")));
        assertThrows(org.springframework.web.server.ResponseStatusException.class, () -> service.update(
                objectMapper.readTree("{\"auto_update_enabled\":true}")));
    }
}
