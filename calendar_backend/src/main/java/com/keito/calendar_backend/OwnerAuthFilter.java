package com.keito.calendar_backend;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.net.URLDecoder;
import java.security.MessageDigest;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;
import org.springframework.beans.factory.annotation.Autowired;

@Component
public class OwnerAuthFilter extends OncePerRequestFilter {
    private final String ownerToken;
    private final SecurityAlertService securityAlertService;

    public OwnerAuthFilter(@Value("${OWNER_AUTH_TOKEN:}") String ownerToken) {
        this(ownerToken, null);
    }

    @Autowired
    public OwnerAuthFilter(@Value("${OWNER_AUTH_TOKEN:}") String ownerToken,
                           @Autowired(required = false) SecurityAlertService securityAlertService) {
        this.ownerToken = ownerToken == null ? "" : ownerToken.trim();
        this.securityAlertService = securityAlertService;
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        String contextPath = request.getContextPath();
        String requestUri = request.getRequestURI();
        String relativeUriPath = requestUri;
        if (contextPath != null && !contextPath.isEmpty()
                && requestUri.startsWith(contextPath)) {
            relativeUriPath = requestUri.substring(contextPath.length());
        }
        return "OPTIONS".equalsIgnoreCase(request.getMethod())
                || (!isOwnerEndpoint(relativeUriPath)
                && !isOwnerEndpoint(request.getServletPath()));
    }

    private boolean isOwnerEndpoint(String rawPath) {
        if (rawPath == null) {
            return false;
        }
        if (isNormalizedOwnerPath(rawPath)) {
            return true;
        }
        try {
            return isNormalizedOwnerPath(
                    URLDecoder.decode(rawPath, StandardCharsets.UTF_8));
        } catch (IllegalArgumentException ignored) {
            return false;
        }
    }

    private boolean isNormalizedOwnerPath(String rawPath) {
        String normalized = rawPath
                .replaceAll(";[^/]*", "")
                .replaceAll("/{2,}", "/");
        return normalized.equals("/api/owner")
                || normalized.startsWith("/api/owner/");
    }

    @Override
    protected void doFilterInternal(
            HttpServletRequest request,
            HttpServletResponse response,
            FilterChain filterChain
    ) throws ServletException, IOException {
        String authorization = request.getHeader("Authorization");
        String providedToken = authorization != null && authorization.startsWith("Bearer ")
                ? authorization.substring(7).trim()
                : "";
        if (ownerToken.isEmpty() || providedToken.isEmpty()
                || !MessageDigest.isEqual(
                        ownerToken.getBytes(StandardCharsets.UTF_8),
                        providedToken.getBytes(StandardCharsets.UTF_8))) {
            if (securityAlertService != null) {
                securityAlertService.recordOwnerAuthFailure(
                        request.getRequestURI(), request.getMethod(), request);
            }
            response.setStatus(HttpServletResponse.SC_UNAUTHORIZED);
            response.setContentType("application/json");
            response.setCharacterEncoding(StandardCharsets.UTF_8.name());
            response.getWriter().write("{\"error\":\"Unauthorized\"}");
            return;
        }
        if (securityAlertService != null) {
            securityAlertService.clearOwnerAuthFailures(request);
        }
        filterChain.doFilter(request, response);
    }
}
