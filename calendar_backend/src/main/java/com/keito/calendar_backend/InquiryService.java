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
    private static final Set<String> CATEGORIES = Set.of("CALENDAR", "BUG", "FEATURE", "GENERAL");
    private static final List<String> APP_KEYWORDS = List.of(
            "calendar", "event", "schedule", "todo", "payroll", "settings",
            "notification", "timezone", "ui", "bug", "feature",
            "カレンダー", "予定", "タスク", "給料", "設定", "通知", "不具合", "機能");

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
            throw new IllegalArgumentException("Category must be CALENDAR, BUG, FEATURE, or GENERAL");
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

        boolean copilotTriggered = isCopilotTriggered(category, title, description, request.autoUpdateRequested());
        List<String> labels = copilotTriggered
                ? List.of("user-inquiry", "copilot-auto-update")
                : List.of("user-inquiry");
        String issueTitle = "[User Inquiry][" + category + "] " + title;
        String issueBody = formatIssueBody(category, title, description, request.autoUpdateRequested());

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
            return new SubmissionResult("submitted", issueNumber.asInt(), issueUrl.asText(), copilotTriggered);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new InquiryServiceException(HttpStatus.BAD_GATEWAY, "GitHub issue submission was interrupted", e);
        } catch (IOException e) {
            throw new InquiryServiceException(HttpStatus.BAD_GATEWAY, "Could not submit the GitHub issue", e);
        }
    }

    static boolean isCopilotTriggered(
            String category,
            String title,
            String description,
            boolean autoUpdateRequested
    ) {
        String normalizedCategory = category == null ? "" : category.trim().toUpperCase(Locale.ROOT);
        if (autoUpdateRequested || Set.of("CALENDAR", "FEATURE", "BUG").contains(normalizedCategory)) {
            return true;
        }
        String content = ((title == null ? "" : title) + " " + (description == null ? "" : description))
                .toLowerCase(Locale.ROOT);
        return APP_KEYWORDS.stream().anyMatch(content::contains);
    }

    private String formatIssueBody(String category, String title, String description, boolean autoUpdateRequested) {
        return """
                ## User inquiry

                **Category:** %s
                **Copilot auto-update requested:** %s

                ## Subject

                %s

                ## Details

                %s

                ## Repository guidance

                Review `.github/copilot-instructions.md` before proposing or implementing any change. Follow the repository's Issue-First and one-branch/one-PR workflow.
                """.formatted(
                category,
                autoUpdateRequested ? "Yes" : "No",
                title,
                description);
    }

    public record SubmissionResult(String status, int issueNumber, String issueUrl, boolean copilotTriggered) {}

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
