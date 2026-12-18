package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.timeout;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.never;

import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.mock.web.MockFilterChain;

class OwnerAuthFilterTest {
    @Test
    void ownerAuthFailuresPersistAndEmailOnlyOnThirdAttempt() throws Exception {
        SecurityAlertRepository alertRepository = mock(SecurityAlertRepository.class);
        TriageSettingsRepository settingsRepository = mock(TriageSettingsRepository.class);
        AuthService authService = mock(AuthService.class);
        TriageSettings settings = new TriageSettings();
        settings.setSecurityAlertEmail("owner@example.com");
        settings.setSecurityAlertsEnabled(true);
        org.mockito.Mockito.when(settingsRepository.findById(1))
                .thenReturn(java.util.Optional.of(settings));
        org.mockito.Mockito.when(alertRepository.save(any(SecurityAlert.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));
        SecurityAlertService service =
                new SecurityAlertService(alertRepository, settingsRepository, authService);
        MockHttpServletRequest request = ownerRequest();
        request.setRemoteAddr("192.0.2.10");

        service.recordOwnerAuthFailure("/api/owner/users/stats", "GET", request);
        service.recordOwnerAuthFailure("/api/owner/users/stats", "GET", request);
        org.mockito.Mockito.verify(authService, never()).sendEmail(any(), any(), any());

        service.recordOwnerAuthFailure("/api/owner/users/stats", "GET", request);
        org.mockito.ArgumentCaptor<SecurityAlert> captor =
                org.mockito.ArgumentCaptor.forClass(SecurityAlert.class);
        verify(alertRepository, timeout(2000).times(4)).save(captor.capture());
        java.util.List<SecurityAlert> capturedAlerts = captor.getAllValues();
        assertEquals(4, capturedAlerts.size());
        assertEquals(1, capturedAlerts.get(0).getHitCount());
        assertFalse(capturedAlerts.get(0).isEmailSent());
        assertEquals(2, capturedAlerts.get(1).getHitCount());
        assertFalse(capturedAlerts.get(1).isEmailSent());
        assertEquals(3, capturedAlerts.get(2).getHitCount());
        assertEquals(3, capturedAlerts.get(3).getHitCount());
        assertTrue(capturedAlerts.get(3).isEmailSent());
        verify(authService, timeout(2000).times(1)).sendEmail(
                eq("owner@example.com"), any(), org.mockito.ArgumentMatchers.contains("count 3"));
    }

    @Test
    void clearOwnerAuthFailuresStartsCounterAtOne() {
        SecurityAlertRepository alertRepository = mock(SecurityAlertRepository.class);
        TriageSettingsRepository settingsRepository = mock(TriageSettingsRepository.class);
        AuthService authService = mock(AuthService.class);
        org.mockito.Mockito.when(alertRepository.save(any(SecurityAlert.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));
        SecurityAlertService service =
                new SecurityAlertService(alertRepository, settingsRepository, authService);
        MockHttpServletRequest request = ownerRequest();
        request.setRemoteAddr("192.0.2.11");

        service.recordOwnerAuthFailure("/api/owner/users/stats", "GET", request);
        service.recordOwnerAuthFailure("/api/owner/users/stats", "GET", request);
        service.clearOwnerAuthFailures(request);
        service.recordOwnerAuthFailure("/api/owner/users/stats", "GET", request);

        org.mockito.ArgumentCaptor<SecurityAlert> captor =
                org.mockito.ArgumentCaptor.forClass(SecurityAlert.class);
        verify(alertRepository, org.mockito.Mockito.times(3)).save(captor.capture());
        assertEquals(1, captor.getAllValues().get(2).getHitCount());
        verify(authService, never()).sendEmail(any(), any(), any());
    }

    @Test
    void successfulBearerAuthenticationClearsOwnerAuthFailures() throws Exception {
        SecurityAlertService service = mock(SecurityAlertService.class);
        OwnerAuthFilter filter = new OwnerAuthFilter("configured-secret", service);
        MockHttpServletRequest request = ownerRequest();
        request.addHeader("Authorization", "Bearer configured-secret");
        MockHttpServletResponse response = new MockHttpServletResponse();
        MockFilterChain chain = new MockFilterChain();

        filter.doFilter(request, response, chain);

        verify(service).clearOwnerAuthFailures(request);
    }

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
