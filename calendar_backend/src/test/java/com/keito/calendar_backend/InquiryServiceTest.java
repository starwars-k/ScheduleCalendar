package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import java.net.http.HttpClient;
import java.net.http.HttpResponse;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;

class InquiryServiceTest {
    private final ObjectMapper objectMapper = new ObjectMapper();
    private TriageSettings settings;
    private GeminiService geminiService;
    private InquiryService inquiryService;
    private UserInquiryRepository inquiryRepository;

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
        inquiryRepository = mock(UserInquiryRepository.class);
        inquiryService = new InquiryService(
                objectMapper, triageService, inquiryRepository, "", HttpClient.newHttpClient());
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
        settings.setAllowUiChange(false);
        var disabledUi = evaluate("UI", "Improve calendar colors", "The calendar color contrast is too low.");
        assertFalse(disabledUi.eligible());

        settings.setAllowUiChange(true);
        assertTrue(evaluate("UI", "Improve calendar colors", "The calendar color contrast is too low.").eligible());
        assertFalse(evaluate("BUG", "Calendar login issue", "I forgot password and cannot sign in.").eligible());

        settings.setExcludeAccountSupport(false);
        assertTrue(evaluate("BUG", "Calendar login issue", "I forgot password and cannot sign in.").eligible());
    }

    @Test
    void actionableGeneralTodoPerformanceInquiryIsEligibleByDefault() {
        var result = evaluate(
                "GENERAL",
                "Todo page too slow",
                "The task list takes too long to open and respond.");

        assertTrue(result.eligible());
        assertEquals("DEFAULT_RULES", result.ruleCategory());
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

    @Test
    void persistsInquiryBeforeReportingMissingGithubConfiguration() {
        when(inquiryRepository.saveAndFlush(org.mockito.ArgumentMatchers.any()))
                .thenAnswer(invocation -> invocation.getArgument(0));

        var exception = assertThrows(
                InquiryService.InquiryServiceException.class,
                () -> inquiryService.submit(new InquiryRequest(
                        "GENERAL", "A calendar question", "How does the calendar setting work?")));

        assertEquals(HttpStatus.SERVICE_UNAVAILABLE, exception.getStatus());
        var inquiryCaptor = org.mockito.ArgumentCaptor.forClass(UserInquiry.class);
        verify(inquiryRepository).saveAndFlush(inquiryCaptor.capture());
        UserInquiry saved = inquiryCaptor.getValue();
        assertEquals("A calendar question", saved.getSubject());
        assertEquals("How does the calendar setting work?", saved.getDetails());
        assertEquals("GENERAL", saved.getCategory());
        assertEquals("needs-owner-approval", saved.getTriageLabel());
        assertEquals("OPEN", saved.getStatus());
        assertEquals("UNUPDATED", saved.getManualStatus());
    }

    @Test
    @SuppressWarnings("unchecked")
    void linksPersistedInquiryToCreatedUserInquiryIssue() throws Exception {
        HttpClient httpClient = mock(HttpClient.class);
        HttpResponse<String> response = mock(HttpResponse.class);
        when(response.statusCode()).thenReturn(201);
        when(response.body()).thenReturn("{\"number\":321}");
        when(httpClient.<String>send(
                org.mockito.ArgumentMatchers.any(),
                org.mockito.ArgumentMatchers.any())).thenReturn(response);
        when(inquiryRepository.saveAndFlush(org.mockito.ArgumentMatchers.any()))
                .thenAnswer(invocation -> invocation.getArgument(0));
        GitHubWorkflowDispatcher workflowDispatcher = mock(GitHubWorkflowDispatcher.class);
        InquiryService service = new InquiryService(
                objectMapper,
                new InquiryTriageService(
                        new TriageSettingsService(mockSettingsRepository(), objectMapper),
                        geminiService,
                        objectMapper),
                inquiryRepository,
                "github-token",
                httpClient,
                workflowDispatcher);

        service.submit(new InquiryRequest(
                "GENERAL", "Calendar page too slow", "The calendar events take too long to render."));

        var savedInquiries = org.mockito.ArgumentCaptor.forClass(UserInquiry.class);
        verify(inquiryRepository, org.mockito.Mockito.times(2)).saveAndFlush(savedInquiries.capture());
        assertEquals(321, savedInquiries.getAllValues().get(1).getGithubIssueNumber());
        verify(workflowDispatcher).dispatchAssignCopilot(321);
        org.mockito.InOrder order = org.mockito.Mockito.inOrder(inquiryRepository, httpClient);
        order.verify(inquiryRepository).saveAndFlush(org.mockito.ArgumentMatchers.any());
        order.verify(httpClient).send(
                org.mockito.ArgumentMatchers.any(),
                org.mockito.ArgumentMatchers.any());
        order.verify(inquiryRepository).saveAndFlush(org.mockito.ArgumentMatchers.any());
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
