package com.keito.calendar_backend;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

@Service
public class InquiryService {
    private static final URI GITHUB_ISSUES_URI =
            URI.create("https://api.github.com/repos/starwars-k/ScheduleCalendar/issues");
    private static final Set<String> CATEGORIES = Set.of("CALENDAR", "UI", "BUG", "FEATURE", "GENERAL");

    private final ObjectMapper objectMapper;
    private final HttpClient httpClient;
    private final String githubToken;
    private final InquiryTriageService triageService;
    private final UserInquiryRepository inquiryRepository;
    private final GitHubWorkflowDispatcher workflowDispatcher;

    @Autowired
    public InquiryService(
            ObjectMapper objectMapper,
            InquiryTriageService triageService,
            UserInquiryRepository inquiryRepository,
            @Value("${GITHUB_TOKEN:}") String githubToken,
            GitHubWorkflowDispatcher workflowDispatcher
    ) {
        this(
                objectMapper,
                triageService,
                inquiryRepository,
                githubToken,
                HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(10)).build(),
                workflowDispatcher);
    }

    InquiryService(
            ObjectMapper objectMapper,
            InquiryTriageService triageService,
            UserInquiryRepository inquiryRepository,
            String githubToken,
            HttpClient httpClient
    ) {
        this(
                objectMapper,
                triageService,
                inquiryRepository,
                githubToken,
                httpClient,
                new GitHubWorkflowDispatcher(objectMapper, githubToken, httpClient));
    }

    InquiryService(
            ObjectMapper objectMapper,
            InquiryTriageService triageService,
            UserInquiryRepository inquiryRepository,
            String githubToken,
            HttpClient httpClient,
            GitHubWorkflowDispatcher workflowDispatcher
    ) {
        this.objectMapper = objectMapper;
        this.triageService = triageService;
        this.inquiryRepository = inquiryRepository;
        this.githubToken = githubToken;
        this.httpClient = httpClient;
        this.workflowDispatcher = workflowDispatcher;
    }

    public void submit(InquiryRequest request) {
        if (request == null) {
            throw new IllegalArgumentException("Inquiry request is required");
        }
        String category = request.category() == null
                ? ""
                : TextInputRules.sanitize(request.category()).toUpperCase(Locale.ROOT);
        String title = request.title() == null ? "" : TextInputRules.sanitize(request.title());
        String description = request.description() == null
                ? ""
                : TextInputRules.sanitize(request.description());

        if (TextInputRules.length(category) > TextInputRules.INQUIRY_CATEGORY_MAX
                || !CATEGORIES.contains(category)) {
            throw new IllegalArgumentException("Category must be CALENDAR, UI, BUG, FEATURE, or GENERAL");
        }
        if (title.isBlank() || TextInputRules.length(title) > TextInputRules.INQUIRY_TITLE_MAX) {
            throw new IllegalArgumentException("Subject is required and must be 200 characters or fewer");
        }
        if (description.isBlank()
                || TextInputRules.length(description) > TextInputRules.INQUIRY_DETAILS_MAX) {
            throw new IllegalArgumentException("Details are required and must be 10000 characters or fewer");
        }
        AutoUpdateEligibility eligibility;
        try {
            InquiryTriageService.Decision decision =
                    triageService.evaluate(new InquiryRequest(category, title, description));
            eligibility = new AutoUpdateEligibility(
                    decision.eligible(), decision.ruleCategory(), decision.reason());
        } catch (GeminiService.GeminiServiceException exception) {
            throw new InquiryServiceException(
                    exception.getStatus(), "Inquiry triage is temporarily unavailable", exception);
        }
        UserInquiry inquiry = new UserInquiry();
        inquiry.setSubject(title);
        inquiry.setDetails(description);
        inquiry.setCategory(category);
        inquiry.setTriageLabel(eligibility.eligible() ? "copilot-auto-update" : "needs-owner-approval");
        inquiry.setTriageReason(eligibility.reason());
        inquiry.setStatus("OPEN");
        inquiry.setManualStatus(eligibility.eligible() ? "AUTO_PENDING" : "UNUPDATED");
        inquiryRepository.saveAndFlush(inquiry);

        if (githubToken == null || githubToken.isBlank()) {
            throw new InquiryServiceException(HttpStatus.SERVICE_UNAVAILABLE, "GitHub issue submission is not configured");
        }

        List<String> labels = eligibility.eligible()
                ? List.of("user-inquiry", "copilot-auto-update")
                : List.of("user-inquiry", "needs-owner-approval", "Unupdated");
        String issueTitle = "[User Inquiry][" + category + "] " + title;
        String issueBody = formatIssueBody(category, title, description, eligibility);

        try {
            String payload = objectMapper.writeValueAsString(Map.of(
                    "title", issueTitle,
                    "body", issueBody,
                    "labels", labels));
            HttpRequest httpRequest = HttpRequest.newBuilder()
                    .uri(GITHUB_ISSUES_URI)
                    .timeout(Duration.ofSeconds(20))
                    .header("Authorization", "Bearer " + githubToken)
                    .header("Accept", "application/vnd.github+json")
                    .header("X-GitHub-Api-Version", "2022-11-28")
                    .header("User-Agent", "ScheduleCalendar")
                    .header("Content-Type", "application/json")
                    .POST(HttpRequest.BodyPublishers.ofString(payload))
                    .build();
            HttpResponse<String> response = httpClient.send(httpRequest, HttpResponse.BodyHandlers.ofString());
            if (response.statusCode() != 201) {
                throw new InquiryServiceException(
                        HttpStatus.BAD_GATEWAY,
                        "GitHub issue creation failed (HTTP " + response.statusCode() + ")");
            }
            if (response.body() == null || response.body().isBlank()) {
                throw new InquiryServiceException(HttpStatus.BAD_GATEWAY, "GitHub returned an invalid issue");
            }
            JsonNode createdIssue = objectMapper.readTree(response.body());
            if (createdIssue == null || !createdIssue.path("number").canConvertToInt()) {
                throw new InquiryServiceException(HttpStatus.BAD_GATEWAY, "GitHub returned an invalid issue number");
            }
            int issueNumber = createdIssue.path("number").asInt();
            if (issueNumber < 1) {
                throw new InquiryServiceException(HttpStatus.BAD_GATEWAY, "GitHub returned an invalid issue number");
            }
            inquiry.setGithubIssueNumber(issueNumber);
            inquiryRepository.saveAndFlush(inquiry);
            if (eligibility.eligible()) {
                workflowDispatcher.dispatchAssignCopilot(issueNumber);
            }
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new InquiryServiceException(HttpStatus.BAD_GATEWAY, "GitHub issue submission was interrupted", e);
        } catch (IOException e) {
            throw new InquiryServiceException(HttpStatus.BAD_GATEWAY, "Could not submit the GitHub issue", e);
        }
    }

    public AutoUpdateEligibility evaluateAutoUpdateEligibility(InquiryRequest request) {
        InquiryTriageService.Decision decision = triageService.evaluate(request);
        return new AutoUpdateEligibility(decision.eligible(), decision.ruleCategory(), decision.reason());
    }

    private String formatIssueBody(
            String category,
            String title,
            String description,
            AutoUpdateEligibility eligibility
    ) {
        return """
                ## User inquiry

                **Category:** %s
                **Triage:** %s
                **Rule category:** %s
                **Reason:** %s

                ## Subject

                %s

                ## Details

                %s

                ## Repository guidance

                Review `.github/copilot-instructions.md` before proposing or implementing any change. Follow the repository's Issue-First and one-branch/one-PR workflow.
                """.formatted(
                category,
                eligibility.eligible() ? "Eligible for Copilot auto-update" : "Needs owner approval",
                eligibility.ruleCategory(),
                eligibility.reason(),
                title,
                description);
    }

    public record AutoUpdateEligibility(boolean eligible, String ruleCategory, String reason) {}

    public static class InquiryServiceException extends RuntimeException {
        private final HttpStatus status;

        public InquiryServiceException(HttpStatus status, String message) {
            super(message);
            this.status = status;
        }

        public InquiryServiceException(HttpStatus status, String message, Throwable cause) {
            super(message, cause);
            this.status = status;
        }

        public HttpStatus getStatus() {
            return status;
        }
    }
}
