package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.net.http.HttpClient;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

class InquiryServiceTest {
    private InquiryService inquiryService;

    @BeforeEach
    void setUp() {
        inquiryService = new InquiryService(new ObjectMapper(), "", HttpClient.newHttpClient());
    }

    @Test
    void uiAndBugRequestsQualifyAfterPassingMinimumChecks() {
        var ui = evaluate("UI", "Improve layout", "Move the header controls.", true);
        var bug = evaluate("BUG", "Fix button", "Clicking this closes the dialog.", true);

        assertTrue(ui.eligible());
        assertEquals("EXISTING_UI_OR_FIX", ui.ruleCategory());
        assertTrue(bug.eligible());
        assertEquals("EXISTING_UI_OR_FIX", bug.ruleCategory());
    }

    @Test
    void coreDomainFeaturesQualifyForCalendarTodoAndPayroll() {
        var calendar = evaluate("CALENDAR", "Add MONTH view", "Show it in the calendar.", true);
        var todo = evaluate("FEATURE", "Add task priority", "Tasks need a priority selector.", true);
        var payroll = evaluate("FEATURE", "Add hourly wage", "Show hourly wages in payroll.", true);
        var japanese = evaluate("FEATURE", "給与の表示", "月給の見込みを表示したいです。", true);

        assertTrue(calendar.eligible());
        assertTrue(todo.eligible());
        assertTrue(payroll.eligible());
        assertTrue(japanese.eligible());
        assertEquals("CORE_DOMAIN_NEW_FEATURE", calendar.ruleCategory());
    }

    @Test
    void otherAndGeneralFeatureRequestsNeedOwnerApproval() {
        var unrelatedFeature = evaluate("FEATURE", "Add a theme", "Support a new color theme.", true);
        var generalCalendarQuestion = evaluate("GENERAL", "Calendar help", "How do I add an event?", true);

        assertFalse(unrelatedFeature.eligible());
        assertEquals("NEEDS_APPROVAL", unrelatedFeature.ruleCategory());
        assertFalse(generalCalendarQuestion.eligible());
    }

    @Test
    void optInSpecificityAndPersonalSupportAreRequired() {
        var notRequested = evaluate("BUG", "Fix reminder", "The event notification does not appear.", false);
        var shortTitle = evaluate("BUG", "Fix", "The event notification does not appear.", true);
        var shortDescription = evaluate("UI", "Improve layout", "Looks bad", true);
        var minimumSpecificity = evaluate("UI", "Test", "1234567890", true);
        var passwordRequest = evaluate("UI", "Improve login", "I forgot password and cannot log in.", true);
        var japaneseAccountRequest = evaluate("BUG", "アカウント削除", "退会したいので対応してください。", true);

        assertFalse(notRequested.eligible());
        assertEquals("Copilot auto-update was not requested.", notRequested.reason());
        assertFalse(shortTitle.eligible());
        assertFalse(shortDescription.eligible());
        assertTrue(minimumSpecificity.eligible());
        assertFalse(passwordRequest.eligible());
        assertFalse(japaneseAccountRequest.eligible());
        assertEquals("NEEDS_APPROVAL", passwordRequest.ruleCategory());
    }

    private InquiryService.AutoUpdateEligibility evaluate(
            String category,
            String title,
            String description,
            boolean autoUpdateRequested
    ) {
        return inquiryService.evaluateAutoUpdateEligibility(
                new InquiryRequest(category, title, description, autoUpdateRequested));
    }
}
