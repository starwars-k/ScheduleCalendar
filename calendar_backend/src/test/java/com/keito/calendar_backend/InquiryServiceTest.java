package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import java.net.http.HttpClient;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

class InquiryServiceTest {
    private final ObjectMapper objectMapper = new ObjectMapper();
    private TriageSettings settings;
    private GeminiService geminiService;
    private InquiryService inquiryService;

    @BeforeEach
    void setUp() {
        settings = new TriageSettings();
        settings.setId(1);
        TriageSettingsRepository repository = mock(TriageSettingsRepository.class);
        when(repository.findById(1)).thenReturn(Optional.of(settings));
        TriageSettingsService settingsService = new TriageSettingsService(repository, objectMapper);
        geminiService = mock(GeminiService.class);
        InquiryTriageService triageService =
                new InquiryTriageService(settingsService, geminiService, objectMapper);
        inquiryService = new InquiryService(
                objectMapper, triageService, "", HttpClient.newHttpClient());
    }

    @Test
    void bugReportMustMeetLengthAndEnabledScopeRules() {
        var eligible = evaluate("BUG", "Fix calendar display", "Calendar events show the wrong date.");
        assertTrue(eligible.eligible());

        settings.setScopeCalendar(false);
        var disabledScope = evaluate("BUG", "Fix calendar display", "Calendar events show the wrong date.");
        assertFalse(disabledScope.eligible());
        assertEquals("NEEDS_APPROVAL", disabledScope.ruleCategory());
    }

    @Test
    void categoryFlagsAndAccountSupportExclusionAreApplied() {
        var disabledUi = evaluate("UI", "Improve calendar colors", "The calendar color contrast is too low.");
        assertFalse(disabledUi.eligible());

        settings.setAllowUiChange(true);
        assertTrue(evaluate("UI", "Improve calendar colors", "The calendar color contrast is too low.").eligible());
        assertFalse(evaluate("BUG", "Calendar login issue", "I forgot password and cannot sign in.").eligible());

        settings.setExcludeAccountSupport(false);
        assertTrue(evaluate("BUG", "Calendar login issue", "I forgot password and cannot sign in.").eligible());
    }

    @Test
    void automationAndConfiguredLengthsRequireOwnerApprovalWhenTheyFail() {
        assertFalse(evaluate("BUG", "Fix", "Calendar events show the wrong date.").eligible());
        assertFalse(evaluate("BUG", "Fix calendar display", "Wrong date.").eligible());

        settings.setAutoUpdateEnabled(false);
        assertFalse(evaluate("BUG", "Fix calendar display", "Calendar events show the wrong date.").eligible());
    }

    @Test
    void enabledCustomRulesAreEvaluatedWithGeminiAfterDefaultConditions() {
        settings.setCustomRules("[{\"instruction\":\"Review all event deletion requests\",\"enabled\":true,\"action\":\"needs-owner-approval\"}]");
        ObjectNode response = objectMapper.createObjectNode()
                .put("decision", "needs-owner-approval")
                .put("reason", "The inquiry matches an owner review rule.");
        when(geminiService.generateJson(org.mockito.ArgumentMatchers.anyString())).thenReturn(response);

        var result = evaluate("BUG", "Fix calendar display", "Calendar events show the wrong date.");

        assertFalse(result.eligible());
        assertEquals("CUSTOM_RULES", result.ruleCategory());
        assertEquals("The inquiry matches an owner review rule.", result.reason());
    }

    @Test
    void rejectsOverlongInquiryFieldsBeforeTriage() {
        InquiryRequest request = new InquiryRequest(
                "BUG",
                "Valid subject",
                "d".repeat(TextInputRules.INQUIRY_DETAILS_MAX + 1));
        assertThrows(IllegalArgumentException.class, () -> inquiryService.submit(request));
    }

    private InquiryTriageService.Decision evaluate(String category, String title, String description) {
        return new InquiryTriageService(
                new TriageSettingsService(mockSettingsRepository(), objectMapper),
                geminiService,
                objectMapper).evaluate(new InquiryRequest(category, title, description));
    }

    private TriageSettingsRepository mockSettingsRepository() {
        TriageSettingsRepository repository = mock(TriageSettingsRepository.class);
        when(repository.findById(1)).thenReturn(Optional.of(settings));
        return repository;
    }
}
