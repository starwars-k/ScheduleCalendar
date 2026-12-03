package com.keito.calendar_backend;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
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
        HttpResponse<String> updatedIssue = response("""
                {"number":504,"state":"open","labels":[{"name":"user-inquiry"},{"name":"copilot-auto-update"}]}
                """);
        HttpClient httpClient = mock(HttpClient.class);
        when(httpClient.<String>send(any(), any())).thenReturn(initialIssue, labelUpdate, labelUpdate, updatedIssue);

        OwnerInquiryService service =
                new OwnerInquiryService(objectMapper, repository, "github-token", httpClient);

        Map<String, Object> result = service.approve(504);

        org.junit.jupiter.api.Assertions.assertEquals(true, result.get("success"));
        org.junit.jupiter.api.Assertions.assertEquals("copilot-auto-update", persisted.getTriageLabel());
        org.mockito.Mockito.verify(repository).saveAndFlush(persisted);
    }

    @SuppressWarnings("unchecked")
    private static HttpResponse<String> response(String body) {
        HttpResponse<String> response = mock(HttpResponse.class);
        when(response.statusCode()).thenReturn(200);
        when(response.body()).thenReturn(body);
        return response;
    }
}
