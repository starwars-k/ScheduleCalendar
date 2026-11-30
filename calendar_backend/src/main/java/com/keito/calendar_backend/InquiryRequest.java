package com.keito.calendar_backend;

public record InquiryRequest(
        String category,
        String title,
        String description,
        boolean autoUpdateRequested
) {}
