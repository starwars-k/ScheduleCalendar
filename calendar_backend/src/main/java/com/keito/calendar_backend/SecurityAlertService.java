package com.keito.calendar_backend;

import jakarta.annotation.PreDestroy;
import jakarta.servlet.http.HttpServletRequest;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.data.domain.PageRequest;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.web.context.request.RequestContextHolder;
import org.springframework.web.context.request.ServletRequestAttributes;
import org.springframework.web.server.ResponseStatusException;

@Service
public class SecurityAlertService {
    private static final Logger logger = LoggerFactory.getLogger(SecurityAlertService.class);
    private static final long BURST_WINDOW_MS = 5L * 60L * 1000L;
    private static final long EMAIL_COOLDOWN_MS = 15L * 60L * 1000L;
    private static final long OWNER_AUTH_WINDOW_MS = 15L * 60L * 1000L;
    private static final int OWNER_AUTH_EMAIL_THRESHOLD = 3;

    private final SecurityAlertRepository alertRepository;
    private final TriageSettingsRepository settingsRepository;
    private final AuthService authService;
    private final ExecutorService emailExecutor =
            Executors.newSingleThreadExecutor(r -> {
                Thread thread = new Thread(r, "security-alert-email");
                thread.setDaemon(true);
                return thread;
            });
    private final ConcurrentHashMap<String, BurstWindow> burstWindows = new ConcurrentHashMap<>();
    private final ConcurrentHashMap<String, BurstWindow> ownerAuthFailures = new ConcurrentHashMap<>();
    private final ConcurrentHashMap<String, Long> emailCooldowns = new ConcurrentHashMap<>();

    private record BurstWindow(long startMillis, int count) {}

    @Autowired
    public SecurityAlertService(
            @Autowired(required = false) SecurityAlertRepository alertRepository,
            @Autowired(required = false) TriageSettingsRepository settingsRepository,
            @Autowired(required = false) AuthService authService
    ) {
        this.alertRepository = alertRepository;
        this.settingsRepository = settingsRepository;
        this.authService = authService;
    }

    public SecurityAlertService() {
        this(null, null, null);
    }

    @PreDestroy
    public void destroy() {
        emailExecutor.shutdown();
    }

    public void recordOwnerAuthFailure(String endpointPath, String httpMethod, HttpServletRequest request) {
        pruneExpired();
        String ip = safeClientIp(request);
        long now = System.currentTimeMillis();
        int[] countHolder = new int[1];
        ownerAuthFailures.compute(ip, (ignored, current) -> {
            int nextCount;
            long start;
            if (current == null || now - current.startMillis() >= OWNER_AUTH_WINDOW_MS) {
                nextCount = 1;
                start = now;
            } else {
                nextCount = current.count() + 1;
                start = current.startMillis();
            }
            countHolder[0] = nextCount;
            if (nextCount >= OWNER_AUTH_EMAIL_THRESHOLD) {
                return null;
            }
            return new BurstWindow(start, nextCount);
        });
        int count = countHolder[0];
        boolean shouldEmail = count >= OWNER_AUTH_EMAIL_THRESHOLD;
        String summary = shouldEmail
                ? "Owner authentication failed (" + count + " failures in 15 min)"
                : "Owner authentication failed (" + count + "/" + OWNER_AUTH_EMAIL_THRESHOLD + ")";
        persist("OWNER_AUTH_FAILURE", "HIGH", summary, null, null, null,
                ip, httpMethod, endpointPath, count, ip, shouldEmail);
    }

    public void clearOwnerAuthFailures(HttpServletRequest request) {
        ownerAuthFailures.remove(safeClientIp(request));
    }

    public void recordCrossUserAccess(String resourceType, Long resourceId, Long actorUserId,
                                      String httpMethod, String endpointPath) {
        String ip = safeClientIp(null);
        persist("CROSS_USER_ACCESS", "HIGH", "Cross-user resource access attempt",
                resourceType, resourceId, actorUserId, ip, httpMethod, endpointPath, 1, ip);
    }

    public void recordLoginFailure(HttpServletRequest request) {
        recordBurst("LOGIN_FAILURE_BURST", "MEDIUM", "Repeated login failures",
                safeClientIp(request), null, null, null, null, null);
    }

    public void recordRateLimitExceeded(String endpointPath, HttpServletRequest request) {
        recordBurst("RATE_LIMIT_EXCEEDED", "MEDIUM", "Rate limit exceeded",
                safeClientIp(request), null, null, null, "GET", endpointPath);
    }

    public void recordServerError(String endpointPath, String httpMethod, HttpServletRequest request) {
        recordBurst("SERVER_ERROR_BURST", "MEDIUM", "Repeated server errors",
                "global", null, null, null, httpMethod, endpointPath);
    }

    private void recordBurst(String eventType, String severity, String summary, String key,
                             String resourceType, Long resourceId, Long actorUserId,
                             String httpMethod, String endpointPath) {
        try {
            pruneExpired();
            long now = System.currentTimeMillis();
            BurstWindow updated = burstWindows.compute(key, (ignored, current) -> {
                if (current == null || now - current.startMillis() >= BURST_WINDOW_MS) {
                    return new BurstWindow(now, 1);
                }
                return new BurstWindow(current.startMillis(), current.count() + 1);
            });
            if (updated.count() >= 5) {
                burstWindows.remove(key);
                persist(eventType, severity, summary, resourceType, resourceId, actorUserId,
                        "global".equals(key) ? null : key, httpMethod, endpointPath, 5, key);
            }
        } catch (Exception e) {
            logger.warn("Security alert burst tracking failed");
        }
    }

    private void persist(String eventType, String severity, String summary,
                         String resourceType, Long resourceId, Long actorUserId,
                         String clientIp, String httpMethod, String endpointPath,
                         int hitCount, String cooldownKey) {
        persist(eventType, severity, summary, resourceType, resourceId, actorUserId,
                clientIp, httpMethod, endpointPath, hitCount, cooldownKey, true);
    }

    private void persist(String eventType, String severity, String summary,
                         String resourceType, Long resourceId, Long actorUserId,
                         String clientIp, String httpMethod, String endpointPath,
                         int hitCount, String cooldownKey, boolean sendEmail) {
        if (alertRepository == null) return;
        try {
            pruneExpired();
            SecurityAlert alert = new SecurityAlert();
            alert.setEventType(truncate(eventType, 50));
            alert.setSeverity(truncate(severity, 20));
            alert.setSummary(truncate(summary, 255));
            alert.setResourceType(truncate(resourceType, 40));
            alert.setResourceId(resourceId);
            alert.setActorUserId(actorUserId);
            alert.setClientIp(truncate(clientIp, 64));
            alert.setHttpMethod(truncate(httpMethod, 10));
            alert.setEndpointPath(truncateEndpoint(endpointPath));
            alert.setHitCount(hitCount);
            alert.setEmailSent(false);
            alert.setRead(false);
            alert = alertRepository.save(alert);
            if (!sendEmail) {
                return;
            }

            long now = System.currentTimeMillis();
            String cooldownId = eventType + ":" + cooldownKey;
            Long previous = emailCooldowns.putIfAbsent(cooldownId, now);
            if (previous != null && now - previous < EMAIL_COOLDOWN_MS) {
                return;
            }
            if (previous != null) {
                emailCooldowns.put(cooldownId, now);
            }
            enqueueEmail(alert);
        } catch (Exception e) {
            logger.warn("Security alert could not be recorded");
        }
    }

    private void enqueueEmail(SecurityAlert alert) {
        if (authService == null || settingsRepository == null) return;
        try {
            TriageSettings settings = settingsRepository.findById(1).orElse(null);
            if (settings == null || !settings.isSecurityAlertsEnabled()
                    || settings.getSecurityAlertEmail() == null
                    || settings.getSecurityAlertEmail().isBlank()) {
                return;
            }
            String to = settings.getSecurityAlertEmail().trim();
            String subject = "Schedule Calendar security alert";
            String body = "A security alert was recorded: " + alert.getEventType()
                    + " (severity " + alert.getSeverity() + ", count " + alert.getHitCount() + ").";
            emailExecutor.execute(() -> {
                try {
                    authService.sendEmail(to, subject, body);
                    alert.setEmailSent(true);
                    alertRepository.save(alert);
                } catch (Exception e) {
                    logger.warn("Security alert email delivery failed");
                }
            });
        } catch (Exception e) {
            logger.warn("Security alert email setup failed");
        }
    }

    public void sendTestEmail() {
        if (settingsRepository == null || authService == null) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                    "Security alert email is not configured");
        }
        TriageSettings settings = settingsRepository.findById(1).orElse(null);
        String email = settings == null ? null : settings.getSecurityAlertEmail();
        if (email == null || email.isBlank()
                || email.length() > 255
                || !email.trim().matches("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$")) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST,
                    "Security alert email is not configured");
        }
        try {
            authService.sendEmail(email.trim(), "Schedule Calendar security alert test",
                    "This is a test security alert email.");
        } catch (Exception e) {
            throw new ResponseStatusException(HttpStatus.BAD_GATEWAY,
                    "Email sending for security alerts is temporarily unavailable");
        }
    }

    private void pruneExpired() {
        long now = System.currentTimeMillis();
        burstWindows.entrySet().removeIf(entry ->
                now - entry.getValue().startMillis() >= BURST_WINDOW_MS);
        ownerAuthFailures.entrySet().removeIf(entry ->
                now - entry.getValue().startMillis() >= OWNER_AUTH_WINDOW_MS);
        emailCooldowns.entrySet().removeIf(entry ->
                now - entry.getValue() >= EMAIL_COOLDOWN_MS);
    }

    public Map<String, Object> listAlerts(boolean unreadOnly, int limit) {
        int safeLimit = Math.max(1, Math.min(200, limit));
        List<SecurityAlert> alerts;
        if (alertRepository == null) {
            alerts = List.of();
        } else if (unreadOnly) {
            alerts = alertRepository.findByReadFalseOrderByCreatedAtDescIdDesc(PageRequest.of(0, safeLimit));
        } else {
            alerts = alertRepository.findAllByOrderByCreatedAtDescIdDesc(PageRequest.of(0, safeLimit));
        }
        List<Map<String, Object>> rows = alerts.stream()
                .map(this::toMap)
                .toList();
        LinkedHashMap<String, Object> result = new LinkedHashMap<>();
        result.put("alerts", rows);
        result.put("unreadCount", alertRepository == null ? 0L : alertRepository.countByReadFalse());
        return result;
    }

    public Map<String, Object> markRead(Long id) {
        if (alertRepository == null) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Security alert not found");
        }
        SecurityAlert alert = alertRepository.findById(id)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Security alert not found"));
        alert.setRead(true);
        alertRepository.save(alert);
        return Map.of("id", id, "isRead", true);
    }

    public Map<String, Object> markAllRead() {
        int updated = alertRepository == null ? 0 : alertRepository.markAllRead();
        return Map.of("updatedCount", updated);
    }

    public Map<String, Object> deleteRead(Long id) {
        if (alertRepository == null) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Security alert not found");
        }
        SecurityAlert alert = alertRepository.findById(id)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Security alert not found"));
        if (!alert.isRead()) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Unread security alerts cannot be deleted");
        }
        int deleted = alertRepository.deleteReadById(id);
        if (deleted == 0) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Security alert not found");
        }
        return Map.of("id", id, "deleted", true);
    }

    public Map<String, Object> deleteAllRead() {
        int deleted = alertRepository == null ? 0 : alertRepository.deleteAllRead();
        return Map.of("deletedCount", deleted);
    }

    private Map<String, Object> toMap(SecurityAlert alert) {
        LinkedHashMap<String, Object> map = new LinkedHashMap<>();
        map.put("id", alert.getId());
        map.put("eventType", alert.getEventType());
        map.put("severity", alert.getSeverity());
        map.put("summary", alert.getSummary());
        map.put("resourceType", alert.getResourceType());
        map.put("resourceId", alert.getResourceId());
        map.put("actorUserId", alert.getActorUserId());
        map.put("clientIp", alert.getClientIp());
        map.put("httpMethod", alert.getHttpMethod());
        map.put("endpointPath", alert.getEndpointPath());
        map.put("hitCount", alert.getHitCount());
        map.put("emailSent", alert.isEmailSent());
        map.put("isRead", alert.isRead());
        map.put("createdAt", alert.getCreatedAt() == null ? null
                : alert.getCreatedAt().atOffset(ZoneOffset.UTC).toInstant().toString());
        return map;
    }

    String safeClientIp(HttpServletRequest request) {
        if (request == null
                && RequestContextHolder.getRequestAttributes() instanceof ServletRequestAttributes attributes) {
            request = attributes.getRequest();
        }
        if (request == null) return "unknown";
        String forwarded = request.getHeader("X-Forwarded-For");
        if (forwarded != null && !forwarded.isBlank()) {
            String first = forwarded.split(",", 2)[0].trim();
            if (!first.isBlank()) return truncate(first, 64);
        }
        return truncate(request.getRemoteAddr(), 64);
    }

    private String truncateEndpoint(String value) {
        if (value == null) return null;
        int query = value.indexOf('?');
        String path = query >= 0 ? value.substring(0, query) : value;
        return truncate(path, 255);
    }

    private String truncate(String value, int max) {
        if (value == null) return null;
        return value.length() <= max ? value : value.substring(0, max);
    }
}
