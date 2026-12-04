package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.net.http.HttpClient;
import java.net.http.HttpResponse;
import java.util.List;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;

class InquiryServiceTest {
    private final ObjectMapper objectMapper = new ObjectMapper();
    private TriageSettings settings;
    private InquiryService inquiryService;
    private UserInquiryRepository inquiryRepository;

    @BeforeEach
    void setUp() {
        settings = new TriageSettings();
        settings.setId(1);
        TriageSettingsRepository repository = mock(TriageSettingsRepository.class);
        when(repository.findById(1)).thenReturn(Optional.of(settings));
        TriageSettingsService settingsService = new TriageSettingsService(repository);
        InquiryTriageService triageService = new InquiryTriageService(settingsService);
        inquiryRepository = mock(UserInquiryRepository.class);
        inquiryService = new InquiryService(
                objectMapper, triageService, inquiryRepository, "", HttpClient.newHttpClient());
    }

    @Test
    void builtInRulesApproveClearBugsTargetedPerformanceAndMinorUiImprovements() {
        assertTrue(evaluate("BUG", "Calendar events crash", "Fix the event view crash.").eligible());
        var result = evaluate(
                "GENERAL",
                "Todo page too slow",
                "The task list takes too long to open and respond.");
        assertTrue(result.eligible());
        assertEquals("BUILT_IN_RULES", result.ruleCategory());
        assertTrue(evaluate("UI", "Improve button spacing", "The button layout needs better spacing.").eligible());
    }

    @Test
    void builtInRulesRequireApprovalForDisabledAutomationHighRiskAndAmbiguousRequests() {
        settings.setAutoUpdateEnabled(false);
        assertFalse(evaluate("BUG", "Fix calendar display", "Calendar events show the wrong date.").eligible());
        settings.setAutoUpdateEnabled(true);
        assertFalse(evaluate("FEATURE", "Change database schema", "Add a new schema migration.").eligible());
        assertFalse(evaluate("GENERAL", "Update authentication", "Change the login security flow.").eligible());
        assertFalse(evaluate("GENERAL", "Add payment support", "Change billing and payment logic.").eligible());
        assertFalse(evaluate("GENERAL", "Please improve it", "Make the app better.").eligible());
    }

    @Test
    void issueLabelsReflectCopilotEligibilityOrOwnerApproval() {
        assertEquals(List.of("user-inquiry", "copilot-auto-update"), InquiryService.issueLabels(true));
        assertEquals(
                List.of("user-inquiry", "needs-owner-approval", "Unupdated"),
                InquiryService.issueLabels(false));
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
        settings.setAutoUpdateEnabled(false);
        when(inquiryRepository.saveAndFlush(org.mockito.ArgumentMatchers.any()))
                .thenAnswer(invocation -> invocation.getArgument(0));

        var exception = assertThrows(
                InquiryService.InquiryServiceException.class,
                () -> inquiryService.submit(new InquiryRequest(
                        "GENERAL", "Todo page too slow", "The task list takes too long to open and respond.")));

        assertEquals(HttpStatus.SERVICE_UNAVAILABLE, exception.getStatus());
        var inquiryCaptor = org.mockito.ArgumentCaptor.forClass(UserInquiry.class);
        verify(inquiryRepository).saveAndFlush(inquiryCaptor.capture());
        UserInquiry saved = inquiryCaptor.getValue();
        assertEquals("Todo page too slow", saved.getSubject());
        assertEquals("The task list takes too long to open and respond.", saved.getDetails());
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
                new InquiryTriageService(new TriageSettingsService(mockSettingsRepository())),
                inquiryRepository,
                "github-token",
                httpClient,
                workflowDispatcher);

        service.submit(new InquiryRequest(
                "GENERAL", "Calendar page too slow", "The calendar events take too long to render."));

        var savedInquiries = org.mockito.ArgumentCaptor.forClass(UserInquiry.class);
        verify(inquiryRepository, org.mockito.Mockito.times(2)).saveAndFlush(savedInquiries.capture());
        assertEquals(321, savedInquiries.getAllValues().get(1).getGithubIssueNumber());
        assertEquals("copilot-auto-update", savedInquiries.getAllValues().get(0).getTriageLabel());
        assertEquals("AUTO_PENDING", savedInquiries.getAllValues().get(0).getManualStatus());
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
                new TriageSettingsService(mockSettingsRepository()))
                .evaluate(new InquiryRequest(category, title, description));
    }

    private TriageSettingsRepository mockSettingsRepository() {
        TriageSettingsRepository repository = mock(TriageSettingsRepository.class);
        when(repository.findById(1)).thenReturn(Optional.of(settings));
        return repository;
    }
}
