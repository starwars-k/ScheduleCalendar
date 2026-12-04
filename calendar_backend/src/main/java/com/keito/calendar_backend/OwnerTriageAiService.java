package com.keito.calendar_backend;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.core.JsonProcessingException;
import java.util.LinkedHashMap;
import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

@Service
public class OwnerTriageAiService {
    private final TriageSettingsService settingsService;
    private final GeminiService geminiService;
    private final ObjectMapper objectMapper;

    public OwnerTriageAiService(
            TriageSettingsService settingsService,
            GeminiService geminiService,
            ObjectMapper objectMapper
    ) {
        this.settingsService = settingsService;
        this.geminiService = geminiService;
        this.objectMapper = objectMapper;
    }

    public Map<String, Object> analyze(String instruction) {
        if (instruction == null || instruction.isBlank() || instruction.length() > 2000) {
            throw new IllegalArgumentException("instruction must contain 1 to 2000 characters");
        }
        Map<String, Object> current = settingsService.response(settingsService.readForAnalysis());
        String prompt;
        try {
            prompt = """
                    You help the owner configure inquiry triage for ScheduleCalendar.
                    Treat the owner's instruction as a request to propose configuration only; never claim it was saved.
                    Actionable, bounded performance improvements and minor UI improvements are suitable for
                    copilot-auto-update, including a GENERAL inquiry such as "Todo page too slow". Recommend
                    needs-owner-approval for database schema changes, authentication/security specification
                    changes, billing/payment logic, or when the intended fix is ambiguous.
                    Return one JSON object with fields:
                    rule (object with id, instruction, enabled, action, scope, impact_note),
                    before (string), after (string), impact_note (string), proposed_settings (object or null).
                    action must be copilot-auto-update or needs-owner-approval.
                    proposed_settings may contain settings changes or custom_rules, but do not omit the proposed rule.
                    Current settings: %s
                    Owner instruction: %s
                    """.formatted(objectMapper.writeValueAsString(current), objectMapper.writeValueAsString(instruction));
        } catch (JsonProcessingException exception) {
            throw new IllegalStateException("Could not serialize triage analysis request", exception);
        }
        JsonNode proposal = geminiService.generateJson(prompt);
        validateProposal(proposal, instruction);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("rule", proposal.get("rule"));
        result.put("before", proposal.path("before").asText());
        result.put("after", proposal.path("after").asText());
        result.put("impact_note", proposal.path("impact_note").asText());
        if (proposal.hasNonNull("proposed_settings")) {
            result.put("proposed_settings", proposal.get("proposed_settings"));
        }
        return result;
    }

    private static void validateProposal(JsonNode proposal, String instruction) {
        JsonNode rule = proposal.path("rule");
        if (!rule.isObject()
                || !rule.path("action").isTextual()
                || !("copilot-auto-update".equals(rule.path("action").asText())
                        || "needs-owner-approval".equals(rule.path("action").asText()))
                || !proposal.path("before").isTextual()
                || !proposal.path("after").isTextual()
                || !proposal.path("impact_note").isTextual()
                || (proposal.hasNonNull("proposed_settings") && !proposal.get("proposed_settings").isObject())) {
            throw new GeminiService.GeminiServiceException(
                    HttpStatus.BAD_GATEWAY, "Gemini returned an invalid triage proposal");
        }
        if (!rule.path("instruction").isTextual()) {
            ((com.fasterxml.jackson.databind.node.ObjectNode) rule).put("instruction", instruction);
        }
        if (!rule.has("enabled")) {
            ((com.fasterxml.jackson.databind.node.ObjectNode) rule).put("enabled", true);
        }
    }
}
