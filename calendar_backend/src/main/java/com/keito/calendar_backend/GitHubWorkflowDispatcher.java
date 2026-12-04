package com.keito.calendar_backend;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

@Service
public class GitHubWorkflowDispatcher {
    private static final Logger LOGGER = LoggerFactory.getLogger(GitHubWorkflowDispatcher.class);
    private static final URI WORKFLOW_DISPATCH_URI = URI.create(
            "https://api.github.com/repos/starwars-k/ScheduleCalendar/actions/workflows/"
                    + "assign-copilot-on-label.yml/dispatches");

    private final ObjectMapper objectMapper;
    private final String githubToken;
    private final HttpClient httpClient;

    @Autowired
    public GitHubWorkflowDispatcher(
            ObjectMapper objectMapper,
            @Value("${GITHUB_TOKEN:}") String githubToken
    ) {
        this(
                objectMapper,
                githubToken,
                HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(10)).build());
    }

    GitHubWorkflowDispatcher(ObjectMapper objectMapper, String githubToken, HttpClient httpClient) {
        this.objectMapper = objectMapper;
        this.githubToken = githubToken == null ? "" : githubToken.trim();
        this.httpClient = httpClient;
    }

    public void dispatchAssignCopilot(int issueNumber) {
        ObjectNode inputs = objectMapper.createObjectNode().put("issue_number", Integer.toString(issueNumber));
        ObjectNode payload = objectMapper.createObjectNode()
                .put("ref", "main")
                .set("inputs", inputs);
        try {
            HttpRequest request = HttpRequest.newBuilder()
                    .uri(WORKFLOW_DISPATCH_URI)
                    .timeout(Duration.ofSeconds(20))
                    .header("Authorization", "Bearer " + githubToken)
                    .header("Accept", "application/vnd.github+json")
                    .header("X-GitHub-Api-Version", "2022-11-28")
                    .header("User-Agent", "ScheduleCalendar")
                    .header("Content-Type", "application/json")
                    .POST(HttpRequest.BodyPublishers.ofString(objectMapper.writeValueAsString(payload)))
                    .build();
            HttpResponse<String> response = httpClient.send(request, HttpResponse.BodyHandlers.ofString());
            if (response.statusCode() == 204) {
                LOGGER.info("Dispatched assign-copilot-on-label workflow for issue #{}", issueNumber);
            } else {
                LOGGER.warn(
                        "Could not dispatch assign-copilot-on-label workflow for issue #{} (HTTP {})",
                        issueNumber,
                        response.statusCode());
            }
        } catch (InterruptedException exception) {
            Thread.currentThread().interrupt();
            LOGGER.warn("Workflow dispatch was interrupted for issue #{}", issueNumber, exception);
        } catch (IOException exception) {
            LOGGER.warn("Workflow dispatch failed for issue #{}", issueNumber, exception);
        }
    }
}
