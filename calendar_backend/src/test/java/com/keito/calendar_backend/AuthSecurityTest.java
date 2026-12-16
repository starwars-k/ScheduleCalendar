package com.keito.calendar_backend;

import jakarta.servlet.http.HttpServletRequest;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.mock.web.MockFilterChain;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.web.filter.CorsFilter;

import java.net.http.HttpClient;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

class AuthSecurityTest {
    @Test
    void corsAllowsOnlyConfiguredOrigins() throws Exception {
        CorsFilter filter = new WebConfig().corsFilter();

        assertCorsOrigin(filter, "https://starwars-k.github.io", true);
        assertCorsOrigin(filter, "https://schedulecalendar.pages.dev", true);
        assertCorsOrigin(filter, "http://localhost:3000", true);
        assertCorsOrigin(filter, "http://127.0.0.1:8080", true);
        assertCorsOrigin(filter, "https://other.pages.dev", false);
        assertCorsOrigin(filter, "https://other.vercel.app", false);
        assertCorsOrigin(filter, "https://other.github.io", false);
    }

    @Test
    void authServiceRequiresStrongSecret() {
        assertThrows(IllegalStateException.class, () -> createAuthService(null));
        assertThrows(IllegalStateException.class, () -> createAuthService("short"));
        assertThrows(IllegalStateException.class,
                () -> createAuthService("change-this-secret-key-in-render-env"));

        assertNotNull(createAuthService("  12345678901234567890123456789012  "));
    }

    @Test
    void loginRateLimitReturnsTooManyRequestsAfterTenAttempts() {
        AuthController controller = new AuthController(mock(AuthService.class));
        HttpServletRequest request = requestFrom("198.51.100.1");

        for (int attempt = 0; attempt < 10; attempt++) {
            assertEquals(HttpStatus.UNAUTHORIZED,
                    controller.login(Map.of("identifier", "user", "password", "wrong"), request).getStatusCode());
        }

        var limited = controller.login(Map.of("identifier", "user", "password", "wrong"), request);
        assertRateLimited(limited);
    }

    @Test
    void forgotPasswordRateLimitsByIpAndNormalizedEmail() {
        AuthController ipLimitedController = new AuthController(mock(AuthService.class));
        HttpServletRequest ipRequest = requestFrom("198.51.100.2");

        for (int attempt = 0; attempt < 5; attempt++) {
            var response = ipLimitedController.forgotPassword(
                    Map.of("email", "user" + attempt + "@example.com"), "en", ipRequest);
            assertEquals(HttpStatus.OK, response.getStatusCode());
        }
        assertRateLimited(ipLimitedController.forgotPassword(
                Map.of("email", "sixth@example.com"), "en", ipRequest));

        AuthController emailLimitedController = new AuthController(mock(AuthService.class));
        for (int attempt = 0; attempt < 3; attempt++) {
            var response = emailLimitedController.forgotPassword(
                    Map.of("email", "Example@Email.com"), "en", requestFrom("198.51.100." + (attempt + 3)));
            assertEquals(HttpStatus.OK, response.getStatusCode());
        }
        assertRateLimited(emailLimitedController.forgotPassword(
                Map.of("email", " example@email.com "), "en", requestFrom("198.51.100.6")));
    }

    private static void assertCorsOrigin(CorsFilter filter, String origin, boolean allowed) throws Exception {
        MockHttpServletRequest request = new MockHttpServletRequest("OPTIONS", "/api/auth/login");
        request.addHeader("Origin", origin);
        request.addHeader("Access-Control-Request-Method", "POST");
        MockHttpServletResponse response = new MockHttpServletResponse();

        filter.doFilter(request, response, new MockFilterChain());

        if (allowed) {
            assertEquals(origin, response.getHeader("Access-Control-Allow-Origin"));
        } else {
            assertEquals(403, response.getStatus());
            assertNull(response.getHeader("Access-Control-Allow-Origin"));
        }
    }

    private static AuthService createAuthService(String secret) {
        return new AuthService(null, null, null, null, secret,
                null, null, null, HttpClient.newHttpClient());
    }

    private static HttpServletRequest requestFrom(String ip) {
        HttpServletRequest request = mock(HttpServletRequest.class);
        when(request.getHeader("X-Forwarded-For")).thenReturn(null);
        when(request.getRemoteAddr()).thenReturn(ip);
        return request;
    }

    private static void assertRateLimited(org.springframework.http.ResponseEntity<?> response) {
        assertEquals(HttpStatus.TOO_MANY_REQUESTS, response.getStatusCode());
        @SuppressWarnings("unchecked")
        Map<String, String> body = (Map<String, String>) response.getBody();
        assertNotNull(body);
        assertEquals("RATE_LIMITED", body.get("code"));
        assertEquals("Too many requests. Please try again later.", body.get("error"));
    }
}
