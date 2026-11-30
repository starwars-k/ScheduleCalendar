package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import org.junit.jupiter.api.Test;

class InquiryServiceTest {
    @Test
    void explicitOptInAndAppCategoriesTriggerCopilot() {
        assertTrue(InquiryService.isCopilotTriggered("GENERAL", "Question", "Details", true));
        assertTrue(InquiryService.isCopilotTriggered("CALENDAR", "Question", "Details", false));
        assertTrue(InquiryService.isCopilotTriggered("FEATURE", "Question", "Details", false));
        assertTrue(InquiryService.isCopilotTriggered("BUG", "Question", "Details", false));
    }

    @Test
    void appKeywordsTriggerCopilotForGeneralInquiriesInEnglishAndJapanese() {
        assertTrue(InquiryService.isCopilotTriggered("GENERAL", "Fix timezone", "Details", false));
        assertTrue(InquiryService.isCopilotTriggered("GENERAL", "質問", "予定について", false));
    }

    @Test
    void unrelatedGeneralInquiryDoesNotTriggerCopilot() {
        assertFalse(InquiryService.isCopilotTriggered("GENERAL", "Question", "A general question", false));
    }
}
