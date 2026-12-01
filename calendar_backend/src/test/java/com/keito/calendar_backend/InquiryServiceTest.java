package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.assertThrows;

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
        var ui = evaluate("UI", "Improve layout", "Move the header controls.");
        var bug = evaluate("BUG", "Fix button", "Clicking this closes the dialog.");

        assertTrue(ui.eligible());
        assertEquals("EXISTING_UI_OR_FIX", ui.ruleCategory());
        assertTrue(bug.eligible());
        assertEquals("EXISTING_UI_OR_FIX", bug.ruleCategory());
    }

    @Test
    void coreDomainFeaturesQualifyForCalendarTodoAndPayroll() {
        var calendar = evaluate("CALENDAR", "Add MONTH view", "Show it in the calendar.");
        var todo = evaluate("FEATURE", "Add task priority", "Tasks need a priority selector.");
        var payroll = evaluate("FEATURE", "Add hourly wage", "Show hourly wages in payroll.");
        var japanese = evaluate("FEATURE", "給与の表示", "月給の見込みを表示したいです。");

        assertTrue(calendar.eligible());
        assertTrue(todo.eligible());
        assertTrue(payroll.eligible());
        assertTrue(japanese.eligible());
        assertEquals("CORE_DOMAIN_NEW_FEATURE", calendar.ruleCategory());
    }

    @Test
    void otherAndGeneralFeatureRequestsNeedOwnerApproval() {
        var unrelatedFeature = evaluate("FEATURE", "Add a theme", "Support a new color theme.");
        var generalCalendarQuestion = evaluate("GENERAL", "Calendar help", "How do I add an event?");

        assertFalse(unrelatedFeature.eligible());
        assertEquals("NEEDS_APPROVAL", unrelatedFeature.ruleCategory());
        assertFalse(generalCalendarQuestion.eligible());
    }

    @Test
    void minimumSpecificityAndPersonalSupportAreRequired() {
        var shortTitle = evaluate("BUG", "Fix", "The event notification does not appear.");
        var shortDescription = evaluate("UI", "Improve layout", "Looks bad");
        var minimumSpecificity = evaluate("UI", "Test", "1234567890");
        var passwordRequest = evaluate("UI", "Improve login", "I forgot password and cannot log in.");
        var japaneseAccountRequest = evaluate("BUG", "アカウント削除", "退会したいので対応してください。");

        assertFalse(shortTitle.eligible());
        assertFalse(shortDescription.eligible());
        assertTrue(minimumSpecificity.eligible());
        assertFalse(passwordRequest.eligible());
        assertFalse(japaneseAccountRequest.eligible());
        assertEquals("NEEDS_APPROVAL", passwordRequest.ruleCategory());
    }

    @Test
    void rejectsOverlongInquiryFieldsBeforeSubmissionConfigurationIsChecked() {
        InquiryRequest request = new InquiryRequest(
                "BUG",
                "Valid subject",
                "d".repeat(TextInputRules.INQUIRY_DETAILS_MAX + 1));

        assertThrows(IllegalArgumentException.class, () -> inquiryService.submit(request));
    }

    private InquiryService.AutoUpdateEligibility evaluate(
            String category,
            String title,
            String description
    ) {
        return inquiryService.evaluateAutoUpdateEligibility(
                new InquiryRequest(category, title, description));
    }
}
