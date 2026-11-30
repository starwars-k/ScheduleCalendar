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
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

@Service
public class InquiryService {
    private static final URI GITHUB_ISSUES_URI =
            URI.create("https://api.github.com/repos/starwars-k/ScheduleCalendar/issues");
    private static final Set<String> CATEGORIES = Set.of("CALENDAR", "UI", "BUG", "FEATURE", "GENERAL");
    private static final Set<String> EXISTING_UI_OR_FIX_CATEGORIES = Set.of("UI", "BUG");
    private static final List<String> PERSONAL_ACCOUNT_KEYWORDS = List.of(
            "password", "forgot password", "login issue", "delete my account",
            "パスワード", "ログインできない", "アカウント削除", "退会");
    private static final List<DomainKeywords> CORE_DOMAINS = List.of(
            new DomainKeywords("Calendar", List.of(
                    "calendar", "event", "schedule", "recurring", "repeat", "holiday", "timezone",
                    "notification", "reminder", "year view", "month view", "カレンダー", "予定",
                    "スケジュール", "繰り返し", "祝日", "タイムゾーン", "通知", "年表示", "月表示")),
            new DomainKeywords("To-Do List", List.of(
                    "todo", "to-do", "task", "checklist", "priority", "due date", "タスク", "やること",
                    "期限", "優先度")),
            new DomainKeywords("Payroll", List.of(
                    "payroll", "job", "shift", "salary", "wage", "hourly", "daily", "monthly", "yearly",
                    "bonus", "tax", "withholding", "transport", "allowance", "break", "deduction",
                    "給料", "給与", "シフト", "時給", "日給", "月給", "年収", "ボーナス", "税金",
                    "源泉徴収", "手取り", "交通費", "手当", "賄い", "休憩", "天引き")));

    private final ObjectMapper objectMapper;
    private final HttpClient httpClient;
    private final String githubToken;

    public InquiryService(ObjectMapper objectMapper) {
        this(
                objectMapper,
                System.getenv("GITHUB_TOKEN"),
                HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(10)).build());
    }

    InquiryService(ObjectMapper objectMapper, String githubToken, HttpClient httpClient) {
        this.objectMapper = objectMapper;
        this.githubToken = githubToken;
        this.httpClient = httpClient;
    }

    public SubmissionResult submit(InquiryRequest request) {
        if (request == null) {
            throw new IllegalArgumentException("Inquiry request is required");
        }
        String category = request.category() == null ? "" : request.category().trim().toUpperCase(Locale.ROOT);
        String title = request.title() == null ? "" : request.title().trim();
        String description = request.description() == null ? "" : request.description().trim();

        if (!CATEGORIES.contains(category)) {
            throw new IllegalArgumentException("Category must be CALENDAR, UI, BUG, FEATURE, or GENERAL");
        }
        if (title.isBlank() || title.length() > 200) {
            throw new IllegalArgumentException("Subject is required and must be 200 characters or fewer");
        }
        if (description.isBlank() || description.length() > 10000) {
            throw new IllegalArgumentException("Details are required and must be 10000 characters or fewer");
        }
        if (githubToken == null || githubToken.isBlank()) {
            throw new InquiryServiceException(HttpStatus.SERVICE_UNAVAILABLE, "GitHub issue submission is not configured");
        }

        AutoUpdateEligibility eligibility = evaluateAutoUpdateEligibility(
                new InquiryRequest(category, title, description, request.autoUpdateRequested()));
        List<String> labels = eligibility.eligible()
                ? List.of("user-inquiry", "copilot-auto-update")
                : List.of("user-inquiry", "needs-owner-approval");
        String issueTitle = "[User Inquiry][" + category + "] " + title;
        String issueBody = formatIssueBody(category, title, description, request.autoUpdateRequested(), eligibility);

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

            JsonNode issue = objectMapper.readTree(response.body());
            JsonNode issueNumber = issue == null ? null : issue.get("number");
            JsonNode issueUrl = issue == null ? null : issue.get("html_url");
            if (issueNumber == null || !issueNumber.canConvertToInt()
                    || issueUrl == null || !issueUrl.isTextual() || issueUrl.asText().isBlank()) {
                throw new InquiryServiceException(HttpStatus.BAD_GATEWAY, "GitHub returned an invalid issue response");
            }
            return new SubmissionResult(
                    "submitted",
                    issueNumber.asInt(),
                    issueUrl.asText(),
                    eligibility.eligible(),
                    eligibility.ruleCategory(),
                    eligibility.reason());
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new InquiryServiceException(HttpStatus.BAD_GATEWAY, "GitHub issue submission was interrupted", e);
        } catch (IOException e) {
            throw new InquiryServiceException(HttpStatus.BAD_GATEWAY, "Could not submit the GitHub issue", e);
        }
    }

    public AutoUpdateEligibility evaluateAutoUpdateEligibility(InquiryRequest request) {
        if (request == null) {
            return needsApproval("Inquiry details are required.");
        }
        String category = request.category() == null
                ? ""
                : request.category().trim().toUpperCase(Locale.ROOT);
        String title = request.title() == null ? "" : request.title().trim();
        String description = request.description() == null ? "" : request.description().trim();
        if (!request.autoUpdateRequested()) {
            return needsApproval("Copilot auto-update was not requested.");
        }
        if (title.length() < 4 || description.length() < 10) {
            return needsApproval("The subject must be at least 4 characters and details at least 10 characters.");
        }

        String content = (title + " " + description).toLowerCase(Locale.ROOT);
        if (containsAny(content, PERSONAL_ACCOUNT_KEYWORDS)) {
            return needsApproval("Personal account support requests require owner approval.");
        }
        if (EXISTING_UI_OR_FIX_CATEGORIES.contains(category)) {
            return new AutoUpdateEligibility(
                    true,
                    "EXISTING_UI_OR_FIX",
                    "Existing UI changes and bug fixes are eligible for Copilot auto-update.");
        }
        if ("CALENDAR".equals(category) || "FEATURE".equals(category)) {
            for (DomainKeywords domain : CORE_DOMAINS) {
                if (containsAny(content, domain.keywords())) {
                    return new AutoUpdateEligibility(
                            true,
                            "CORE_DOMAIN_NEW_FEATURE",
                            "The request matches the " + domain.name() + " domain.");
                }
            }
            return needsApproval("New features must relate to Calendar, To-Do List, or Payroll.");
        }
        return needsApproval("General inquiries require owner approval.");
    }

    private static boolean containsAny(String content, List<String> keywords) {
        return keywords.stream().anyMatch(content::contains);
    }

    private static AutoUpdateEligibility needsApproval(String reason) {
        return new AutoUpdateEligibility(false, "NEEDS_APPROVAL", reason);
    }

    private String formatIssueBody(
            String category,
            String title,
            String description,
            boolean autoUpdateRequested,
            AutoUpdateEligibility eligibility
    ) {
        return """
                ## User inquiry

                **Category:** %s
                **Copilot auto-update requested:** %s
                **Eligibility:** %s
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
                autoUpdateRequested ? "Yes" : "No",
                eligibility.eligible() ? "Eligible" : "Needs owner approval",
                eligibility.ruleCategory(),
                eligibility.reason(),
                title,
                description);
    }

    private record DomainKeywords(String name, List<String> keywords) {}

    public record AutoUpdateEligibility(boolean eligible, String ruleCategory, String reason) {}

    public record SubmissionResult(
            String status,
            int issueNumber,
            String issueUrl,
            boolean copilotTriggered,
            String ruleCategory,
            String reason
    ) {}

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
