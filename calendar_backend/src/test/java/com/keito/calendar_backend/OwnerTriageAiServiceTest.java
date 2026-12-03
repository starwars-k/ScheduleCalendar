package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.util.Map;
import java.util.Optional;
import org.junit.jupiter.api.Test;

class OwnerTriageAiServiceTest {
    @Test
    void parsesGeminiJsonAndReturnsReviewableProposalWithoutSaving() throws Exception {
        ObjectMapper mapper = new ObjectMapper();
        String geminiResponse = """
                {"candidates":[{"content":{"parts":[{"text":"{\\"rule\\":{\\"id\\":\\"r-1\\",\\"action\\":\\"needs-owner-approval\\",\\"enabled\\":true},\\"before\\":\\"Before\\",\\"after\\":\\"After\\",\\"impact_note\\":\\"Impact\\",\\"proposed_settings\\":null}"}]}}]}
                """;
        var parsed = GeminiService.parseResponse(geminiResponse, mapper);
        TriageSettingsRepository repository = mock(TriageSettingsRepository.class);
        TriageSettings settings = new TriageSettings();
        when(repository.findById(1)).thenReturn(Optional.of(settings));
        TriageSettingsService settingsService = new TriageSettingsService(repository, mapper);
        GeminiService geminiService = mock(GeminiService.class);
        when(geminiService.generateJson(org.mockito.ArgumentMatchers.anyString())).thenReturn(parsed);
        OwnerTriageAiService service = new OwnerTriageAiService(settingsService, geminiService, mapper);

        Map<String, Object> proposal = service.analyze("Hold all calendar deletion requests");

        assertEquals("Before", proposal.get("before"));
        assertEquals("After", proposal.get("after"));
        assertEquals("Impact", proposal.get("impact_note"));
        assertEquals("Hold all calendar deletion requests",
                ((com.fasterxml.jackson.databind.JsonNode) proposal.get("rule")).path("instruction").asText());
        verify(repository, org.mockito.Mockito.never()).save(org.mockito.ArgumentMatchers.any());
    }

    @Test
    void rejectsGeminiEnvelopeWithoutJsonText() {
        assertThrows(java.io.IOException.class, () -> GeminiService.parseResponse(
                "{\"candidates\":[]}", new ObjectMapper()));
    }
}
