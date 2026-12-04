package com.keito.calendar_backend;

import com.fasterxml.jackson.databind.JsonNode;
import java.util.Map;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/owner")
public class OwnerController {
    private final OwnerUserStatsService userStatsService;
    private final OwnerInquiryService inquiryService;
    private final TriageSettingsService settingsService;
    private final OwnerTriageAiService triageAiService;

    public OwnerController(
            OwnerUserStatsService userStatsService,
            OwnerInquiryService inquiryService,
            TriageSettingsService settingsService,
            OwnerTriageAiService triageAiService
    ) {
        this.userStatsService = userStatsService;
        this.inquiryService = inquiryService;
        this.settingsService = settingsService;
        this.triageAiService = triageAiService;
    }

    @GetMapping("/users/stats")
    public Map<String, Object> userStats(@RequestParam(defaultValue = "daily") String period) {
        return userStatsService.getStats(period);
    }

    @GetMapping("/inquiries")
    public Map<String, Object> inquiries() {
        return Map.of("inquiries", inquiryService.listInquiries());
    }

    @PostMapping("/inquiries/{idOrIssueNumber}/approve")
    public Map<String, Object> approveInquiry(@PathVariable int idOrIssueNumber) {
        return inquiryService.approve(idOrIssueNumber);
    }

    @PostMapping("/inquiries/{idOrIssueNumber}/mark-updated")
    public Map<String, Object> markInquiryUpdated(@PathVariable String idOrIssueNumber) {
        return inquiryService.markUpdated(idOrIssueNumber);
    }

    @GetMapping("/triage-settings")
    public Map<String, Object> getTriageSettings() {
        return settingsService.response(settingsService.getCurrent());
    }

    @PutMapping("/triage-settings")
    public Map<String, Object> updateTriageSettings(@RequestBody JsonNode settings) {
        return settingsService.update(settings);
    }

    @PostMapping("/triage-settings/ai-analyze")
    public ResponseEntity<Map<String, Object>> analyzeTriageSettings(@RequestBody JsonNode request) {
        JsonNode instruction = request == null ? null : request.get("instruction");
        if (instruction == null || !instruction.isTextual()) {
            throw new IllegalArgumentException("instruction is required");
        }
        return ResponseEntity.ok(triageAiService.analyze(instruction.asText()));
    }
}
