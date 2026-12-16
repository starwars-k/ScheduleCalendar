package com.keito.calendar_backend;

import org.springframework.stereotype.Service;

@Service
public class InquiryTriageService {
    public Decision evaluate(InquiryRequest request) {
        return new Decision(false, "NEEDS_APPROVAL", "All inquiries require manual owner review.");
    }

    public record Decision(boolean eligible, String ruleCategory, String reason) {}
}
