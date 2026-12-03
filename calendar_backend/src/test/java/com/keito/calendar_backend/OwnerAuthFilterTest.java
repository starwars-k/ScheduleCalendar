package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

import jakarta.servlet.FilterChain;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;

class OwnerAuthFilterTest {
    @Test
    void missingOrInvalidOwnerTokenIsUnauthorized() throws Exception {
        OwnerAuthFilter filter = new OwnerAuthFilter("configured-secret");
        MockHttpServletResponse missingResponse = new MockHttpServletResponse();
        filter.doFilter(ownerRequest(), missingResponse, (req, res) -> {});
        assertEquals(401, missingResponse.getStatus());
        assertTrue(missingResponse.getContentAsString().contains("Unauthorized"));

        MockHttpServletRequest invalidRequest = ownerRequest();
        invalidRequest.addHeader("Authorization", "Bearer invalid-secret");
        MockHttpServletResponse invalidResponse = new MockHttpServletResponse();
        filter.doFilter(invalidRequest, invalidResponse, (req, res) -> {});
        assertEquals(401, invalidResponse.getStatus());
    }

    @Test
    void correctBearerTokenContinuesAndUnconfiguredTokenFailsClosed() throws Exception {
        OwnerAuthFilter filter = new OwnerAuthFilter("configured-secret");
        MockHttpServletRequest request = ownerRequest();
        request.addHeader("Authorization", "Bearer configured-secret");
        MockHttpServletResponse response = new MockHttpServletResponse();
        boolean[] continued = {false};
        FilterChain chain = (req, res) -> continued[0] = true;
        filter.doFilter(request, response, chain);
        assertTrue(continued[0]);
        assertEquals(200, response.getStatus());

        MockHttpServletResponse missingConfigurationResponse = new MockHttpServletResponse();
        new OwnerAuthFilter("").doFilter(request, missingConfigurationResponse, (req, res) -> {});
        assertEquals(401, missingConfigurationResponse.getStatus());
    }

    private static MockHttpServletRequest ownerRequest() {
        MockHttpServletRequest request = new MockHttpServletRequest("GET", "/api/owner/users/stats");
        request.setRequestURI("/api/owner/users/stats");
        return request;
    }
}
