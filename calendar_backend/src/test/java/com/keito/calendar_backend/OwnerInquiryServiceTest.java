package com.keito.calendar_backend;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.net.http.HttpClient;
import java.net.http.HttpResponse;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

class OwnerInquiryServiceTest {
    @Test
    @SuppressWarnings("unchecked")
    void ownerInquiryRouteReturnsPersistedRecordWithLiveIssueStateAndExcludesPullRequests() throws Exception {
        ObjectMapper objectMapper = new ObjectMapper();
        UserInquiry persisted = new UserInquiry();
        persisted.setId(5L);
        persisted.setSubject("A calendar question");
        persisted.setDetails("How does this setting work?");
        persisted.setCategory("GENERAL");
        persisted.setTriageLabel("needs-owner-approval");
        persisted.setTriageReason("Needs review.");
        persisted.setGithubIssueNumber(501);
        persisted.setStatus("OPEN");
        persisted.setCreatedAt(LocalDateTime.of(2026, 12, 3, 10, 15));

        UserInquiryRepository repository = mock(UserInquiryRepository.class);
        when(repository.findAllByOrderByCreatedAtDesc()).thenReturn(List.of(persisted));

        HttpResponse<String> githubResponse = mock(HttpResponse.class);
        when(githubResponse.statusCode()).thenReturn(200);
        when(githubResponse.body()).thenReturn("""
                [
                  {
                    "number": 501,
                    "title": "[User Inquiry][GENERAL] A calendar question",
                    "state": "closed",
                    "created_at": "2026-12-03T10:15:00Z",
                    "updated_at": "2026-12-03T11:00:00Z",
                    "labels": [{"name": "user-inquiry"}, {"name": "copilot-auto-update"}]
                  },
                  {
                    "number": 502,
                    "pull_request": {"url": "https://api.github.com/repos/example/pulls/502"},
                    "labels": [{"name": "user-inquiry"}]
                  },
                  {
                    "number": 503,
                    "state": "open",
                    "labels": [{"name": "unrelated"}]
                  }
                ]
                """);
        HttpClient httpClient = mock(HttpClient.class);
        when(httpClient.<String>send(any(), any())).thenReturn(githubResponse);

        OwnerInquiryService inquiryService =
                new OwnerInquiryService(objectMapper, repository, "github-token", httpClient);
        OwnerController controller = new OwnerController(
                mock(OwnerUserStatsService.class),
                inquiryService,
                mock(TriageSettingsService.class),
                mock(OwnerTriageAiService.class));
        MockMvc mockMvc = MockMvcBuilders.standaloneSetup(controller)
                .addFilters(new OwnerAuthFilter("owner-token"))
                .build();

        mockMvc.perform(get("/api/owner/inquiries").header("Authorization", "Bearer owner-token"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.inquiries.length()").value(1))
                .andExpect(jsonPath("$.inquiries[0].number").value(501))
                .andExpect(jsonPath("$.inquiries[0].details").value("How does this setting work?"))
                .andExpect(jsonPath("$.inquiries[0].status").value("CLOSED"))
                .andExpect(jsonPath("$.inquiries[0].triage_label").value("copilot-auto-update"))
                .andExpect(jsonPath("$.inquiries[0].pipeline_status").value("AUTO_PENDING"))
                .andExpect(jsonPath("$.inquiries[0].labels[0]").value("user-inquiry"));
    }

    @Test
    void approvalUpdatesMatchingPersistedInquiryTriageLabel() throws Exception {
        ObjectMapper objectMapper = new ObjectMapper();
        UserInquiry persisted = new UserInquiry();
        persisted.setSubject("Calendar improvement");
        persisted.setDetails("Improve this view.");
        persisted.setCategory("UI");
        persisted.setTriageLabel("needs-owner-approval");
        persisted.setTriageReason("Needs review.");
        persisted.setGithubIssueNumber(504);
        persisted.setStatus("OPEN");

        UserInquiryRepository repository = mock(UserInquiryRepository.class);
        when(repository.findByGithubIssueNumber(504)).thenReturn(java.util.Optional.of(persisted));

        HttpResponse<String> initialIssue = response("""
                {"number":504,"state":"open","labels":[{"name":"user-inquiry"},{"name":"needs-owner-approval"}]}
                """);
        HttpResponse<String> labelUpdate = response("[]");
        HttpResponse<String> dispatch = response(204, "");
        HttpResponse<String> updatedIssue = response("""
                {"number":504,"state":"open","labels":[{"name":"user-inquiry"},{"name":"copilot-auto-update"}]}
                """);
        HttpClient httpClient = mock(HttpClient.class);
        when(httpClient.<String>send(any(), any()))
                .thenReturn(initialIssue, labelUpdate, labelUpdate, dispatch, updatedIssue);

        OwnerInquiryService service =
                new OwnerInquiryService(objectMapper, repository, "github-token", httpClient);

        Map<String, Object> result = service.approve(504);

        org.junit.jupiter.api.Assertions.assertEquals(true, result.get("success"));
        org.junit.jupiter.api.Assertions.assertEquals("copilot-auto-update", persisted.getTriageLabel());
        org.junit.jupiter.api.Assertions.assertEquals("AUTO_PENDING", persisted.getManualStatus());
        org.mockito.Mockito.verify(repository).saveAndFlush(persisted);
    }

    @Test
    @SuppressWarnings("unchecked")
    void liveCopilotAssigneeSetsAiUpdatingPipelineStatus() throws Exception {
        UserInquiry persisted = persistedInquiry(505, "copilot-auto-update");
        UserInquiryRepository repository = mock(UserInquiryRepository.class);
        when(repository.findAllByOrderByCreatedAtDesc()).thenReturn(List.of(persisted));
        HttpClient httpClient = mock(HttpClient.class);
        HttpResponse<String> issues = response("""
                [{"number":505,"state":"open","labels":[{"name":"user-inquiry"},{"name":"copilot-auto-update"}],
                  "assignees":[{"login":"copilot-swe-agent[bot]"}]}]
                """);
        HttpResponse<String> timeline = response("[]");
        when(httpClient.<String>send(any(), any())).thenReturn(issues, timeline);

        OwnerInquiryService service = new OwnerInquiryService(
                new ObjectMapper(), repository, "github-token", httpClient);

        Map<String, Object> inquiry = service.listInquiries().get(0);

        org.junit.jupiter.api.Assertions.assertEquals("AI_UPDATING", inquiry.get("pipeline_status"));
        org.junit.jupiter.api.Assertions.assertEquals("AI_UPDATING", persisted.getManualStatus());
        org.mockito.Mockito.verify(repository).saveAndFlush(persisted);
    }

    @Test
    @SuppressWarnings("unchecked")
    void mergedPullRequestIntoMainSetsUpdatedAndAddsUpdatedLabel() throws Exception {
        UserInquiryRepository repository = mock(UserInquiryRepository.class);
        when(repository.findAllByOrderByCreatedAtDesc()).thenReturn(List.of());
        HttpClient httpClient = mock(HttpClient.class);
        HttpResponse<String> issues = response("""
                [{"number":506,"state":"closed","labels":[{"name":"user-inquiry"},{"name":"copilot-auto-update"}],
                  "assignees":[]}]
                """);
        HttpResponse<String> timeline = response("""
                [{"event":"cross-referenced","source":{"issue":{"number":700,"pull_request":{"url":"https://api.github.com/repos/starwars-k/ScheduleCalendar/pulls/700"}}}}]
                """);
        HttpResponse<String> pullRequest = response("""
                {"number":700,"merged":true,"base":{"ref":"main"}}
                """);
        HttpResponse<String> addUpdatedLabel = response("[]");
        when(httpClient.<String>send(any(), any()))
                .thenReturn(issues, timeline, pullRequest, addUpdatedLabel);

        OwnerInquiryService service = new OwnerInquiryService(
                new ObjectMapper(), repository, "github-token", httpClient);

        Map<String, Object> inquiry = service.listInquiries().get(0);

        org.junit.jupiter.api.Assertions.assertEquals("UPDATED", inquiry.get("pipeline_status"));
        org.junit.jupiter.api.Assertions.assertTrue(((List<String>) inquiry.get("labels")).contains("Updated"));
    }

    @Test
    @SuppressWarnings("unchecked")
    void ownerCanMarkUnupdatedInquiryUpdatedAndCloseLinkedIssue() throws Exception {
        UserInquiry persisted = persistedInquiry(504, "needs-owner-approval");
        persisted.setId(7L);
        UserInquiryRepository repository = mock(UserInquiryRepository.class);
        when(repository.findByGithubIssueNumber(504)).thenReturn(java.util.Optional.of(persisted));

        HttpClient httpClient = mock(HttpClient.class);
        HttpResponse<String> initialIssue = response("""
                {"number":504,"state":"open","labels":[{"name":"user-inquiry"},{"name":"needs-owner-approval"},{"name":"Unupdated"}]}
                """);
        HttpResponse<String> removeUnupdated = response("[]");
        HttpResponse<String> removeNeedsOwner = response("[]");
        HttpResponse<String> addUpdated = response("[]");
        HttpResponse<String> closeIssue = response("{\"state\":\"closed\"}");
        when(httpClient.<String>send(any(), any()))
                .thenReturn(initialIssue, removeUnupdated, removeNeedsOwner, addUpdated, closeIssue);
        OwnerInquiryService inquiryService =
                new OwnerInquiryService(new ObjectMapper(), repository, "github-token", httpClient);
        OwnerController controller = new OwnerController(
                mock(OwnerUserStatsService.class),
                inquiryService,
                mock(TriageSettingsService.class),
                mock(OwnerTriageAiService.class));
        MockMvc mockMvc = MockMvcBuilders.standaloneSetup(controller)
                .addFilters(new OwnerAuthFilter("owner-token"))
                .build();

        mockMvc.perform(post("/api/owner/inquiries/504/mark-updated"))
                .andExpect(status().isUnauthorized());
        mockMvc.perform(post("/api/owner/inquiries/504/mark-updated")
                        .header("Authorization", "Bearer owner-token"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.manual_status").value("UPDATED"))
                .andExpect(jsonPath("$.pipeline_status").value("UPDATED"))
                .andExpect(jsonPath("$.status").value("CLOSED"))
                .andExpect(jsonPath("$.labels[1]").value("Updated"));

        org.junit.jupiter.api.Assertions.assertEquals("UPDATED", persisted.getManualStatus());
        org.junit.jupiter.api.Assertions.assertEquals("CLOSED", persisted.getStatus());
        org.mockito.Mockito.verify(repository).saveAndFlush(persisted);
        var requests = org.mockito.ArgumentCaptor.forClass(java.net.http.HttpRequest.class);
        org.mockito.Mockito.verify(httpClient, org.mockito.Mockito.times(5)).send(requests.capture(), any());
        org.junit.jupiter.api.Assertions.assertEquals(
                "PATCH", requests.getAllValues().get(4).method());
        org.junit.jupiter.api.Assertions.assertTrue(requests.getAllValues().get(4).uri().toString().endsWith("/issues/504"));
    }

    private static UserInquiry persistedInquiry(int issueNumber, String triageLabel) {
        UserInquiry persisted = new UserInquiry();
        persisted.setSubject("A calendar question");
        persisted.setDetails("How does this setting work?");
        persisted.setCategory("GENERAL");
        persisted.setTriageLabel(triageLabel);
        persisted.setTriageReason("Needs review.");
        persisted.setGithubIssueNumber(issueNumber);
        persisted.setStatus("OPEN");
        return persisted;
    }

    @SuppressWarnings("unchecked")
    private static HttpResponse<String> response(String body) {
        return response(200, body);
    }

    @SuppressWarnings("unchecked")
    private static HttpResponse<String> response(int statusCode, String body) {
        HttpResponse<String> response = mock(HttpResponse.class);
        when(response.statusCode()).thenReturn(statusCode);
        when(response.body()).thenReturn(body);
        return response;
    }
}
