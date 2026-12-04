package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.ByteBuffer;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Flow;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.Test;

class GitHubWorkflowDispatcherTest {
    @Test
    @SuppressWarnings("unchecked")
    void dispatchesCopilotAssignmentWithMainRefAndIssueNumberInput() throws Exception {
        ObjectMapper objectMapper = new ObjectMapper();
        HttpClient httpClient = mock(HttpClient.class);
        HttpResponse<String> response = mock(HttpResponse.class);
        when(response.statusCode()).thenReturn(204);
        when(httpClient.<String>send(any(), any())).thenReturn(response);
        GitHubWorkflowDispatcher dispatcher =
                new GitHubWorkflowDispatcher(objectMapper, "github-token", httpClient);

        dispatcher.dispatchAssignCopilot(321);

        var requestCaptor = org.mockito.ArgumentCaptor.forClass(HttpRequest.class);
        org.mockito.Mockito.verify(httpClient).send(requestCaptor.capture(), any());
        HttpRequest request = requestCaptor.getValue();
        assertEquals(
                "https://api.github.com/repos/starwars-k/ScheduleCalendar/actions/workflows/"
                        + "assign-copilot-on-label.yml/dispatches",
                request.uri().toString());
        assertEquals("POST", request.method());
        assertEquals("Bearer github-token", request.headers().firstValue("Authorization").orElseThrow());
        JsonNode payload = objectMapper.readTree(readBody(request));
        assertEquals("main", payload.path("ref").asText());
        assertEquals("321", payload.path("inputs").path("issue_number").asText());
    }

    private static String readBody(HttpRequest request) throws InterruptedException {
        AtomicReference<String> body = new AtomicReference<>("");
        CountDownLatch completed = new CountDownLatch(1);
        request.bodyPublisher().orElseThrow().subscribe(new Flow.Subscriber<>() {
            private final StringBuilder content = new StringBuilder();

            @Override
            public void onSubscribe(Flow.Subscription subscription) {
                subscription.request(Long.MAX_VALUE);
            }

            @Override
            public void onNext(ByteBuffer item) {
                byte[] bytes = new byte[item.remaining()];
                item.get(bytes);
                content.append(new String(bytes, java.nio.charset.StandardCharsets.UTF_8));
            }

            @Override
            public void onError(Throwable throwable) {
                completed.countDown();
            }

            @Override
            public void onComplete() {
                body.set(content.toString());
                completed.countDown();
            }
        });
        assertTrue(completed.await(2, TimeUnit.SECONDS));
        return body.get();
    }
}
