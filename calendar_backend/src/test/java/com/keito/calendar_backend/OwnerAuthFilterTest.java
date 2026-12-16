package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.mock.web.MockFilterChain;

class OwnerAuthFilterTest {
    @Test
    void ownerPathWithoutTokenIsUnauthorizedAndBlocksChain() throws Exception {
        OwnerAuthFilter filter = new OwnerAuthFilter("configured-secret");
        assertUnauthorized(filter, "/api/owner/users/stats");
    }

    @Test
    void normalizedOwnerPathsWithoutTokenAreUnauthorizedAndBlockChain() throws Exception {
        OwnerAuthFilter filter = new OwnerAuthFilter("configured-secret");
        assertUnauthorized(filter, "/api/owner;v=1/users/stats");
        assertUnauthorized(filter, "//api//owner/inquiries");
    }

    @Test
    void correctBearerTokenContinues() throws Exception {
        OwnerAuthFilter filter = new OwnerAuthFilter("configured-secret");
        MockHttpServletRequest request = ownerRequest();
        request.addHeader("Authorization", "Bearer configured-secret");
        MockHttpServletResponse response = new MockHttpServletResponse();
        MockFilterChain chain = new MockFilterChain();
        filter.doFilter(request, response, chain);
        assertTrue(chain.getRequest() != null);
        assertEquals(200, response.getStatus());
    }

    @Test
    void nonOwnerAndOptionsRequestsPassThroughWithoutToken() throws Exception {
        OwnerAuthFilter filter = new OwnerAuthFilter("configured-secret");

        assertPassesThrough(filter, new MockHttpServletRequest("GET", "/api/events"));

        MockHttpServletRequest optionsRequest =
                new MockHttpServletRequest("OPTIONS", "/api/owner/users/stats");
        optionsRequest.setRequestURI("/api/owner/users/stats");
        assertPassesThrough(filter, optionsRequest);
    }

    private static void assertUnauthorized(
            OwnerAuthFilter filter,
            String uri
    ) throws Exception {
        MockHttpServletRequest request = new MockHttpServletRequest("GET", uri);
        request.setRequestURI(uri);
        MockHttpServletResponse response = new MockHttpServletResponse();
        MockFilterChain chain = new MockFilterChain();
        filter.doFilter(request, response, chain);
        assertEquals(401, response.getStatus());
        assertTrue(response.getContentAsString().contains("Unauthorized"));
        assertFalse(chain.getRequest() != null);
    }

    private static void assertPassesThrough(
            OwnerAuthFilter filter,
            MockHttpServletRequest request
    ) throws Exception {
        MockHttpServletResponse response = new MockHttpServletResponse();
        MockFilterChain chain = new MockFilterChain();
        filter.doFilter(request, response, chain);
        assertTrue(chain.getRequest() != null);
        assertEquals(200, response.getStatus());
    }

    private static MockHttpServletRequest ownerRequest() {
        MockHttpServletRequest request = new MockHttpServletRequest("GET", "/api/owner/users/stats");
        request.setRequestURI("/api/owner/users/stats");
        return request;
    }
}
