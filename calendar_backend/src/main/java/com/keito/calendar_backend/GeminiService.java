package com.keito.calendar_backend;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

@Service
public class GeminiService {
    private static final String GENERATE_CONTENT_ENDPOINT =
            "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent";

    private final ObjectMapper objectMapper;
    private final String apiKey;
    private final HttpClient httpClient;

    @Autowired
    public GeminiService(ObjectMapper objectMapper, @Value("${GEMINI_API_KEY:}") String apiKey) {
        this(
                objectMapper,
                apiKey,
                HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(10)).build());
    }

    GeminiService(ObjectMapper objectMapper, String apiKey, HttpClient httpClient) {
        this.objectMapper = objectMapper;
        this.apiKey = apiKey == null ? "" : apiKey.trim();
        this.httpClient = httpClient;
    }

    public JsonNode generateJson(String prompt) {
        if (apiKey.isEmpty()) {
            throw new GeminiServiceException(HttpStatus.SERVICE_UNAVAILABLE, "Gemini API is not configured");
        }
        try {
            ObjectNode requestJson = objectMapper.createObjectNode();
            requestJson.putArray("contents")
                    .addObject()
                    .putArray("parts")
                    .addObject()
                    .put("text", prompt);
            requestJson.putObject("generationConfig")
                    .put("responseMimeType", "application/json")
                    .put("temperature", 0.1);
            HttpRequest request = HttpRequest.newBuilder()
                    .uri(URI.create(GENERATE_CONTENT_ENDPOINT))
                    .timeout(Duration.ofSeconds(45))
                    .header("x-goog-api-key", apiKey)
                    .header("Content-Type", "application/json")
                    .POST(HttpRequest.BodyPublishers.ofString(objectMapper.writeValueAsString(requestJson)))
                    .build();
            HttpResponse<String> response = httpClient.send(request, HttpResponse.BodyHandlers.ofString());
            if (response.statusCode() < 200 || response.statusCode() >= 300) {
                throw new GeminiServiceException(
                        HttpStatus.BAD_GATEWAY,
                        "Gemini request failed (HTTP " + response.statusCode() + ")");
            }
            return parseResponse(response.body(), objectMapper);
        } catch (GeminiServiceException exception) {
            throw exception;
        } catch (InterruptedException exception) {
            Thread.currentThread().interrupt();
            throw new GeminiServiceException(HttpStatus.BAD_GATEWAY, "Gemini request was interrupted", exception);
        } catch (IOException | IllegalArgumentException exception) {
            throw new GeminiServiceException(HttpStatus.BAD_GATEWAY, "Gemini returned an invalid response", exception);
        }
    }

    static JsonNode parseResponse(String responseBody, ObjectMapper objectMapper) throws IOException {
        JsonNode envelope = objectMapper.readTree(responseBody);
        JsonNode text = envelope.path("candidates").path(0).path("content").path("parts").path(0).path("text");
        if (!text.isTextual()) {
            throw new IOException("Gemini response did not contain JSON text");
        }
        JsonNode result = objectMapper.readTree(text.asText());
        if (!result.isObject()) {
            throw new IOException("Gemini response JSON must be an object");
        }
        return result;
    }

    public static class GeminiServiceException extends RuntimeException {
        private final HttpStatus status;

        GeminiServiceException(HttpStatus status, String message) {
            super(message);
            this.status = status;
        }

        GeminiServiceException(HttpStatus status, String message, Throwable cause) {
            super(message, cause);
            this.status = status;
        }

        public HttpStatus getStatus() {
            return status;
        }
    }
}
