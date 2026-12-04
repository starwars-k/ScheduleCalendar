package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.mockito.Mockito.verify;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.util.Optional;
import org.mockito.ArgumentCaptor;
import org.junit.jupiter.api.Test;

class TriageSettingsServiceTest {
    private final ObjectMapper objectMapper = new ObjectMapper();

    @Test
    void newTriageSettingsAllowActionableUiAndGeneralInquiriesByDefault() {
        TriageSettings settings = new TriageSettings();

        assertEquals(true, settings.isAllowUiChange());
        assertEquals(true, settings.isAllowGeneralInquiry());
    }

    @Test
    void updateMapsOwnerFrontendCheckboxesToPersistedFlags() throws Exception {
        TriageSettingsRepository repository = mock(TriageSettingsRepository.class);
        when(repository.findById(1)).thenReturn(Optional.empty());
        when(repository.save(org.mockito.ArgumentMatchers.any(TriageSettings.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));
        TriageSettingsService service = new TriageSettingsService(repository, objectMapper);

        var input = objectMapper.readTree("""
                {
                  "auto_update_enabled": true,
                  "target_categories": ["Bug Report", "UI / Design Improvement"],
                  "target_feature_scopes": ["Calendar", "Payroll"],
                  "exclude_personal_account_support": false,
                  "min_subject_length": 8,
                  "min_details_length": 30,
                  "custom_rules": [{"id":"r1","instruction":"Hold calendar deletion","enabled":true,"action":"needs-owner-approval"}]
                }
                """);
        var response = service.update(input);

        assertEquals(1, response.get("id"));
        assertEquals(true, response.get("allow_bug_report"));
        assertEquals(true, response.get("allow_ui_change"));
        assertEquals(false, response.get("allow_feature_request"));
        assertEquals(false, response.get("scope_todo"));
        assertEquals(false, response.get("exclude_account_support"));
        assertEquals(8, response.get("min_subject_length"));
        assertEquals(1, ((java.util.List<?>) response.get("custom_rules")).size());
        ArgumentCaptor<TriageSettings> savedSettings = ArgumentCaptor.forClass(TriageSettings.class);
        verify(repository, org.mockito.Mockito.atLeastOnce()).save(savedSettings.capture());
        assertEquals(input.get("custom_rules"), objectMapper.readTree(savedSettings.getValue().getCustomRules()));
    }

    @Test
    void invalidLengthsAndRulesAreRejected() throws Exception {
        TriageSettingsRepository repository = mock(TriageSettingsRepository.class);
        when(repository.findById(1)).thenReturn(Optional.of(new TriageSettings()));
        TriageSettingsService service = new TriageSettingsService(repository, objectMapper);

        assertThrows(IllegalArgumentException.class, () -> service.update(
                objectMapper.readTree("{\"min_subject_length\":0}")));
        assertThrows(IllegalArgumentException.class, () -> service.update(
                objectMapper.readTree("{\"custom_rules\":[{\"instruction\":\"\",\"enabled\":true}]}")));
    }
}
