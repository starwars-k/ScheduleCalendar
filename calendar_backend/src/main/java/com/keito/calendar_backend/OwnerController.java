package com.keito.calendar_backend;

import com.fasterxml.jackson.databind.JsonNode;
import java.util.Map;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.DeleteMapping;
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
    private final SecurityAlertService securityAlertService;

    public OwnerController(
            OwnerUserStatsService userStatsService,
            OwnerInquiryService inquiryService,
            TriageSettingsService settingsService
    ) {
        this(userStatsService, inquiryService, settingsService, null);
    }

    @org.springframework.beans.factory.annotation.Autowired
    public OwnerController(
            OwnerUserStatsService userStatsService,
            OwnerInquiryService inquiryService,
            TriageSettingsService settingsService,
            @org.springframework.beans.factory.annotation.Autowired(required = false) SecurityAlertService securityAlertService
    ) {
        this.userStatsService = userStatsService;
        this.inquiryService = inquiryService;
        this.settingsService = settingsService;
        this.securityAlertService = securityAlertService;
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

    @GetMapping("/security-alerts")
    public Map<String, Object> securityAlerts(
            @RequestParam(defaultValue = "false") boolean unreadOnly,
            @RequestParam(defaultValue = "100") int limit
    ) {
        return securityAlertService == null
                ? Map.of("alerts", java.util.List.of(), "unreadCount", 0L)
                : securityAlertService.listAlerts(unreadOnly, limit);
    }

    @PostMapping("/security-alerts/{id}/read")
    public Map<String, Object> markSecurityAlertRead(@PathVariable Long id) {
        return securityAlertService.markRead(id);
    }

    @PostMapping("/security-alerts/read-all")
    public Map<String, Object> markAllSecurityAlertsRead() {
        return securityAlertService.markAllRead();
    }

    @PostMapping("/security-alerts/test-email")
    public Map<String, Object> testSecurityAlertEmail() {
        securityAlertService.sendTestEmail();
        return Map.of("sent", true);
    }

    @DeleteMapping("/security-alerts/{id}")
    public Map<String, Object> deleteReadSecurityAlert(@PathVariable Long id) {
        if (securityAlertService == null) {
            throw new org.springframework.web.server.ResponseStatusException(
                    org.springframework.http.HttpStatus.NOT_FOUND, "Security alert not found");
        }
        return securityAlertService.deleteRead(id);
    }

    @DeleteMapping("/security-alerts/read")
    public Map<String, Object> deleteAllReadSecurityAlerts() {
        return securityAlertService == null
                ? Map.of("deletedCount", 0)
                : securityAlertService.deleteAllRead();
    }
}
