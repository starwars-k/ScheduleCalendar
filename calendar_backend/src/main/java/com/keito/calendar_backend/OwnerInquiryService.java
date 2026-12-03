package com.keito.calendar_backend;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.IOException;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.web.server.ResponseStatusException;

@Service
public class OwnerInquiryService {
    private static final String ISSUES_ENDPOINT =
            "https://api.github.com/repos/starwars-k/ScheduleCalendar/issues";

    private final ObjectMapper objectMapper;
    private final String githubToken;
    private final HttpClient httpClient;
    private final UserInquiryRepository inquiryRepository;

    @Autowired
    public OwnerInquiryService(
            ObjectMapper objectMapper,
            UserInquiryRepository inquiryRepository,
            @Value("${GITHUB_TOKEN:}") String githubToken
    ) {
        this(
                objectMapper,
                inquiryRepository,
                githubToken,
                HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(10)).build());
    }

    OwnerInquiryService(
            ObjectMapper objectMapper,
            UserInquiryRepository inquiryRepository,
            String githubToken,
            HttpClient httpClient
    ) {
        this.objectMapper = objectMapper;
        this.inquiryRepository = inquiryRepository;
        this.githubToken = githubToken == null ? "" : githubToken.trim();
        this.httpClient = httpClient;
    }

    public List<Map<String, Object>> listInquiries() {
        List<Map<String, Object>> inquiries = new ArrayList<>();
        Map<Integer, Map<String, Object>> byIssueNumber = new HashMap<>();
        for (UserInquiry record : inquiryRepository.findAllByOrderByCreatedAtDesc()) {
            Map<String, Object> inquiry = toInquiry(record);
            inquiries.add(inquiry);
            if (record.getGithubIssueNumber() != null) {
                byIssueNumber.put(record.getGithubIssueNumber(), inquiry);
            }
        }
        for (int page = 1; ; page++) {
            JsonNode issues = requestJson(URI.create(
                    ISSUES_ENDPOINT + "?state=all&labels=user-inquiry&per_page=100&page=" + page), "GET", null);
            if (!issues.isArray()) {
                throw new ResponseStatusException(HttpStatus.BAD_GATEWAY, "GitHub returned an invalid issue list");
            }
            for (JsonNode issue : issues) {
                if (issue.has("pull_request") || !hasLabel(issue, "user-inquiry")) continue;
                int issueNumber = issue.path("number").asInt();
                Map<String, Object> record = byIssueNumber.get(issueNumber);
                if (record == null) {
                    inquiries.add(toInquiry(issue));
                } else {
                    mergeLiveIssue(record, issue);
                }
            }
            if (issues.size() < 100) {
                inquiries.sort(Comparator.comparing(
                        inquiry -> inquiry.get("created_at") == null
                                ? ""
                                : inquiry.get("created_at").toString(),
                        Comparator.reverseOrder()));
                return inquiries;
            }
        }
    }

    public Map<String, Object> approve(int issueNumber) {
        if (issueNumber < 1) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Issue number must be positive");
        }
        JsonNode issue = requestJson(URI.create(ISSUES_ENDPOINT + "/" + issueNumber), "GET", null);
        if (issue.has("pull_request") || !hasLabel(issue, "user-inquiry")) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "User inquiry was not found");
        }
        if (!hasLabel(issue, "copilot-auto-update")) {
            requestJson(URI.create(ISSUES_ENDPOINT + "/" + issueNumber + "/labels"),
                    "POST", objectMapper.createObjectNode().putArray("labels").add("copilot-auto-update"));
        }
        if (hasLabel(issue, "needs-owner-approval")) {
            String encodedLabel = URLEncoder.encode("needs-owner-approval", StandardCharsets.UTF_8);
            requestJson(URI.create(ISSUES_ENDPOINT + "/" + issueNumber + "/labels/" + encodedLabel),
                    "DELETE", null);
        }
        inquiryRepository.findByGithubIssueNumber(issueNumber).ifPresent(record -> {
            record.setTriageLabel("copilot-auto-update");
            inquiryRepository.saveAndFlush(record);
        });
        JsonNode updated = requestJson(URI.create(ISSUES_ENDPOINT + "/" + issueNumber), "GET", null);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("success", true);
        result.put("issue", toInquiry(updated));
        result.put("labels", labelNames(updated));
        return result;
    }

    private static Map<String, Object> toInquiry(UserInquiry record) {
        String createdAt = record.getCreatedAt() == null
                ? ""
                : record.getCreatedAt().format(DateTimeFormatter.ISO_LOCAL_DATE_TIME);
        List<String> labels = new ArrayList<>(List.of("user-inquiry", record.getTriageLabel()));
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("number", record.getGithubIssueNumber());
        result.put("github_issue_number", record.getGithubIssueNumber());
        result.put("subject", record.getSubject());
        result.put("title", record.getSubject());
        result.put("details", record.getDetails());
        result.put("description", record.getDetails());
        result.put("body", record.getDetails());
        result.put("category", displayCategory(record.getCategory()));
        result.put("triage_label", record.getTriageLabel());
        result.put("triage_reason", record.getTriageReason());
        result.put("status", record.getStatus());
        result.put("state", record.getStatus().toLowerCase(java.util.Locale.ROOT));
        result.put("created_at", createdAt);
        result.put("updated_at", createdAt);
        result.put("labels", labels);
        result.put("label", record.getTriageLabel());
        return result;
    }

    private static void mergeLiveIssue(Map<String, Object> record, JsonNode issue) {
        List<String> labels = labelNames(issue);
        String triageLabel = labels.contains("needs-owner-approval")
                ? "needs-owner-approval"
                : labels.contains("copilot-auto-update") ? "copilot-auto-update" : null;
        String state = issue.path("state").asText("open");
        record.put("state", state);
        record.put("status", state.toUpperCase(java.util.Locale.ROOT));
        record.put("updated_at", issue.path("updated_at").asText(""));
        record.put("body", issue.path("body").asText(""));
        record.put("labels", labels);
        record.put("label", triageLabel);
        if (triageLabel != null) record.put("triage_label", triageLabel);
    }

    private JsonNode requestJson(URI uri, String method, JsonNode payload) {
        if (githubToken.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE, "GitHub API is not configured");
        }
        try {
            HttpRequest.Builder builder = HttpRequest.newBuilder()
                    .uri(uri)
                    .timeout(Duration.ofSeconds(30))
                    .header("Authorization", "Bearer " + githubToken)
                    .header("Accept", "application/vnd.github+json")
                    .header("X-GitHub-Api-Version", "2022-11-28")
                    .header("User-Agent", "ScheduleCalendar")
                    .header("Content-Type", "application/json");
            if ("GET".equals(method)) {
                builder.GET();
            } else if ("DELETE".equals(method)) {
                builder.DELETE();
            } else {
                builder.POST(HttpRequest.BodyPublishers.ofString(objectMapper.writeValueAsString(payload)));
            }
            HttpResponse<String> response = httpClient.send(builder.build(), HttpResponse.BodyHandlers.ofString());
            if (response.statusCode() < 200 || response.statusCode() >= 300) {
                HttpStatus status = response.statusCode() == 404
                        ? HttpStatus.NOT_FOUND : HttpStatus.BAD_GATEWAY;
                throw new ResponseStatusException(status, "GitHub API request failed");
            }
            if (response.body().isBlank()) return objectMapper.createObjectNode();
            return objectMapper.readTree(response.body());
        } catch (ResponseStatusException exception) {
            throw exception;
        } catch (InterruptedException exception) {
            Thread.currentThread().interrupt();
            throw new ResponseStatusException(HttpStatus.BAD_GATEWAY, "GitHub request was interrupted", exception);
        } catch (IOException exception) {
            throw new ResponseStatusException(HttpStatus.BAD_GATEWAY, "GitHub returned an invalid response", exception);
        }
    }

    private Map<String, Object> toInquiry(JsonNode issue) {
        String body = issue.path("body").asText("");
        String category = sectionValue(body, "**Category:**");
        if (category.isBlank()) category = categoryFromTitle(issue.path("title").asText(""));
        String subject = sectionValue(body, "## Subject");
        String description = sectionValue(body, "## Details");
        String triageReason = sectionValue(body, "**Reason:**");
        List<String> labels = labelNames(issue);
        String primaryLabel = labels.contains("needs-owner-approval")
                ? "needs-owner-approval"
                : labels.contains("copilot-auto-update") ? "copilot-auto-update" : null;

        Map<String, Object> result = new LinkedHashMap<>();
        int issueNumber = issue.path("number").asInt();
        String title = subject.isBlank()
                ? cleanIssueTitle(issue.path("title").asText(""))
                : subject;
        String state = issue.path("state").asText("open");
        result.put("number", issueNumber);
        result.put("github_issue_number", issueNumber);
        result.put("subject", title);
        result.put("title", title);
        result.put("details", description);
        result.put("body", body);
        result.put("description", description.isBlank() ? body : description);
        result.put("category", displayCategory(category));
        result.put("triage_label", primaryLabel);
        result.put("triage_reason", triageReason.isBlank() ? "No triage details provided." : triageReason);
        result.put("state", state);
        result.put("status", state.toUpperCase(java.util.Locale.ROOT));
        result.put("created_at", issue.path("created_at").asText(""));
        result.put("updated_at", issue.path("updated_at").asText(""));
        result.put("labels", labels);
        result.put("label", primaryLabel);
        return result;
    }

    private static String sectionValue(String body, String marker) {
        int markerIndex = body.indexOf(marker);
        if (markerIndex < 0) return "";
        int valueStart = markerIndex + marker.length();
        if (marker.startsWith("## ")) {
            while (valueStart < body.length() && (body.charAt(valueStart) == '\n' || body.charAt(valueStart) == '\r')) {
                valueStart++;
            }
            int end = body.indexOf("\n## ", valueStart);
            if (end < 0) end = body.length();
            return body.substring(valueStart, end).trim();
        }
        int end = body.indexOf('\n', valueStart);
        return body.substring(valueStart, end < 0 ? body.length() : end).trim();
    }

    private static String categoryFromTitle(String title) {
        java.util.regex.Matcher matcher =
                java.util.regex.Pattern.compile("^\\[User Inquiry]\\[([^]]+)]").matcher(title);
        return matcher.find() ? matcher.group(1) : "";
    }

    private static String cleanIssueTitle(String title) {
        return title.replaceFirst("^\\[User Inquiry]\\[[^]]+\\]\\s*", "");
    }

    private static String displayCategory(String category) {
        return switch (category.toUpperCase(java.util.Locale.ROOT)) {
            case "BUG" -> "Bug Report";
            case "UI" -> "UI / Design Improvement";
            case "FEATURE" -> "Feature Request";
            case "GENERAL" -> "General Inquiry";
            case "CALENDAR" -> "Calendar";
            default -> category.isBlank() ? "General Inquiry" : category;
        };
    }

    private static boolean hasLabel(JsonNode issue, String expected) {
        for (JsonNode label : issue.path("labels")) {
            if (expected.equals(label.isTextual() ? label.asText() : label.path("name").asText())) return true;
        }
        return false;
    }

    private static List<String> labelNames(JsonNode issue) {
        List<String> names = new ArrayList<>();
        for (JsonNode label : issue.path("labels")) {
            String name = label.isTextual() ? label.asText() : label.path("name").asText();
            if (!name.isBlank()) names.add(name);
        }
        return names;
    }
}
