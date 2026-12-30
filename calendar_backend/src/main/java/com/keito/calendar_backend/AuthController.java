package com.keito.calendar_backend;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.beans.factory.annotation.Autowired;

import com.keito.calendar_backend.User;

import java.time.Duration;
import java.util.concurrent.ConcurrentHashMap;
import java.util.Map;
import java.util.Optional;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.stream.Collectors;

@RestController
@RequestMapping("/api/auth")
public class AuthController {
    private static final Logger logger = LoggerFactory.getLogger(AuthController.class);
    private static final long RATE_LIMIT_WINDOW_MILLIS = Duration.ofMinutes(15).toMillis();
    private static final String RATE_LIMIT_ERROR = "Too many requests. Please try again later.";

    private final AuthService authService;
    private final SecurityAlertService securityAlertService;
    private final ConcurrentHashMap<String, RateLimitWindow> rateLimits = new ConcurrentHashMap<>();

    public AuthController(AuthService authService) {
        this(authService, null);
    }

    @Autowired
    public AuthController(AuthService authService,
                          @Autowired(required = false) SecurityAlertService securityAlertService) {
        this.authService = authService;
        this.securityAlertService = securityAlertService;
    }

    private record RateLimitWindow(long windowStartMillis, int count) {}

    private boolean allowRequest(String key, int limit) {
        long now = System.currentTimeMillis();
        rateLimits.entrySet().removeIf(entry ->
                now - entry.getValue().windowStartMillis() >= RATE_LIMIT_WINDOW_MILLIS);
        RateLimitWindow updated = rateLimits.compute(key, (ignored, current) -> {
            if (current == null || now - current.windowStartMillis() >= RATE_LIMIT_WINDOW_MILLIS) {
                return new RateLimitWindow(now, 1);
            }
            return new RateLimitWindow(current.windowStartMillis(), current.count() + 1);
        });
        return updated.count() <= limit;
    }

    private String clientIp(HttpServletRequest request) {
        if (request == null) {
            return "unknown";
        }
        String forwardedFor = request.getHeader("X-Forwarded-For");
        if (forwardedFor != null && !forwardedFor.isBlank()) {
            String forwardedIp = forwardedFor.split(",", 2)[0].trim();
            if (!forwardedIp.isBlank()) {
                return forwardedIp;
            }
        }
        return request.getRemoteAddr();
    }

    private ResponseEntity<Map<String, String>> rateLimitedResponse() {
        return ResponseEntity.status(HttpStatus.TOO_MANY_REQUESTS).body(Map.of(
                "error", RATE_LIMIT_ERROR,
                "code", "RATE_LIMITED"));
    }

    public ResponseEntity<Map<String, String>> rateLimitedResponse(
            String endpointPath, HttpServletRequest httpRequest) {
        if (securityAlertService != null) {
            securityAlertService.recordRateLimitExceeded(endpointPath, httpRequest);
        }
        return rateLimitedResponse();
    }

    private Map<String, Object> buildAuthResponse(String token, User user) {
        Map<String, Object> res = new java.util.HashMap<>();
        res.put("token", token);
        res.put("username", user.getUsername());
        res.put("email", user.getEmail() != null ? user.getEmail() : "");
        res.put("birthday", user.getBirthday() != null ? user.getBirthday() : "");
        res.put("currency", user.getCurrency() != null ? user.getCurrency() : "USD");
        res.put("appIconStyle", user.getAppIconStyle());
        res.put("userId", user.getId());
        res.put("timezone", user.getTimezone());
        res.put("language", user.getLanguage());
        res.put("seasonalEventCountries", user.getSeasonalEventCountries() == null ? null :
                user.getSeasonalEventCountries().isBlank() ? List.of() :
                List.of(user.getSeasonalEventCountries().split(",")).stream()
                        .map(String::trim).filter(s -> !s.isEmpty()).toList());
        res.put("enableTodoList", user.isEnableTodoList());
        res.put("enablePayroll", user.isEnablePayroll());
        res.put("enableNotifications", user.isEnableNotifications());
        res.put("showBirthdayAge", user.isShowBirthdayAge());
        res.put("taxEnabled", user.isTaxEnabled());
        res.put("taxRatePercent", user.getTaxRatePercent());
        res.put("fixedMonthlyDeduction", user.getFixedMonthlyDeduction());
        res.put("payrollTargetAmount", user.getPayrollTargetAmount());
        res.put("monthlyPayrollTarget", user.getMonthlyPayrollTarget());
        res.put("yearlyPayrollTarget", user.getYearlyPayrollTarget());
        res.put("payrollTargetPeriod", user.getPayrollTargetPeriod());
        res.put("setupComplete", user.isSetupComplete());
        return res;
    }

    @PostMapping("/register")
    public ResponseEntity<?> register(
            @RequestBody Map<String, Object> request,
            HttpServletRequest httpRequest
    ) {
        if (!allowRequest("register:ip:" + clientIp(httpRequest), 5)) {
            return rateLimitedResponse("/api/auth/register", httpRequest);
        }
        String username = request.get("username") != null ? request.get("username").toString() : "";
        String email = request.get("email") != null ? request.get("email").toString() : "";
        String password = request.get("password") != null ? request.get("password").toString() : "";
        String language = request.get("language") != null ? request.get("language").toString() : "en";

        if (username.trim().length() < 3) {
            return ResponseEntity.badRequest().body(Map.of(
                    "code", "INVALID_USERNAME",
                    "error", "Username must be at least 3 characters"));
        }
        if (!email.trim().matches("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$")) {
            return ResponseEntity.badRequest().body(Map.of(
                    "code", "INVALID_EMAIL",
                    "error", "Please enter a valid email address"));
        }
        if (password.length() < 6) {
            return ResponseEntity.badRequest().body(Map.of(
                    "code", "INVALID_PASSWORD",
                    "error", "Password must be at least 6 characters"));
        }

        try {
            String seasonalCountries = request.containsKey("seasonalEventCountries")
                    ? parseSeasonalCountries(request.get("seasonalEventCountries"))
                    : null;
            User user = authService.register(username, email, password, language);
            if (request.containsKey("seasonalEventCountries")) {
                user = authService.saveSeasonalEventCountries(user, seasonalCountries);
            }
            String token = authService.generateToken(user.getId());
            return ResponseEntity.status(HttpStatus.CREATED).body(buildAuthResponse(token, user));
        } catch (IllegalArgumentException e) {
            String message = e.getMessage();
            if (message == null || message.isBlank()) {
                return ResponseEntity.badRequest().body(Map.of(
                        "code", "VALIDATION_ERROR",
                        "error", "Validation failed"));
            }
            if ("Username is already taken".equals(message)) {
                return ResponseEntity.status(HttpStatus.CONFLICT).body(Map.of(
                        "code", "USERNAME_TAKEN",
                        "error", message));
            }
            if ("Email is already registered".equals(message)) {
                return ResponseEntity.status(HttpStatus.CONFLICT).body(Map.of(
                        "code", "EMAIL_TAKEN",
                        "error", message));
            }
            return ResponseEntity.badRequest().body(Map.of(
                    "code", "VALIDATION_ERROR",
                    "error", message));
        } catch (Exception e) {
            logger.error("Registration failed", e);
            return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
                    .body(Map.of(
                            "code", "REGISTRATION_FAILED",
                            "error", "Registration failed"));
        }
    }

    public ResponseEntity<?> register(Map<String, Object> request) {
        return register(request, null);
    }

    @PostMapping("/login")
    public ResponseEntity<?> login(
            @RequestBody Map<String, Object> request,
            HttpServletRequest httpRequest
    ) {
        if (!allowRequest("login:ip:" + clientIp(httpRequest), 10)) {
            return rateLimitedResponse("/api/auth/login", httpRequest);
        }
        String identifier = request.get("identifier") != null
                ? request.get("identifier").toString()
                : (request.get("username") != null ? request.get("username").toString() : "");
        String password = request.get("password") != null ? request.get("password").toString() : "";

        Optional<User> userOpt = authService.authenticate(identifier, password);
        if (userOpt.isEmpty()) {
            if (securityAlertService != null) {
                securityAlertService.recordLoginFailure(httpRequest);
            }
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED)
                    .body(ApiErrorResponse.invalidCredentials(
                            httpRequest.getHeader(HttpHeaders.ACCEPT_LANGUAGE)));
        }

        User user = userOpt.get();
        if (request.containsKey("seasonalEventCountries")) {
            try {
                user = authService.saveSeasonalEventCountries(
                        user, parseSeasonalCountries(request.get("seasonalEventCountries")));
            } catch (IllegalArgumentException e) {
                return ResponseEntity.badRequest().body(Map.of("error", e.getMessage()));
            }
        }
        String token = authService.generateToken(user.getId());
        return ResponseEntity.ok(buildAuthResponse(token, user));
    }

    public ResponseEntity<?> forgotPassword(Map<String, Object> request) {
        return forgotPassword(request, "en", null);
    }

    public ResponseEntity<?> forgotPassword(Map<String, Object> request, String acceptLanguage) {
        return forgotPassword(request, acceptLanguage, null);
    }

    @PostMapping("/forgot-password")
    public ResponseEntity<?> forgotPassword(
            @RequestBody Map<String, Object> request,
            @RequestHeader(value = "Accept-Language", required = false) String acceptLanguage,
            HttpServletRequest httpRequest
    ) {
        String email = request.get("email") != null ? request.get("email").toString().trim() : "";
        String ip = clientIp(httpRequest);
        if (!allowRequest("forgot:ip:" + ip, 5)
                || (!email.isBlank()
                        && !allowRequest("forgot:email:" + email.toLowerCase(Locale.ROOT), 3))) {
            return rateLimitedResponse("/api/auth/forgot-password", httpRequest);
        }
        if (email.isEmpty()) {
            return ResponseEntity.badRequest().body(Map.of("error", "Please enter your email address"));
        }
        if (!email.matches("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$")) {
            return ResponseEntity.badRequest().body(Map.of("error", "Please enter a valid email address"));
        }

        try {
            authService.initiatePasswordReset(email, acceptLanguage);
        } catch (AuthService.PasswordResetDeliveryException e) {
            logger.error("Could not send password reset email", e);
            return ResponseEntity.status(HttpStatus.BAD_GATEWAY)
                    .body(Map.of(
                            "code", "EMAIL_SERVICE_UNAVAILABLE",
                            "error",
                            acceptLanguage != null && acceptLanguage.toLowerCase(java.util.Locale.ROOT).startsWith("ja")
                                    ? "メール送信が一時的に利用できません。しばらくしてから再試行してください。"
                                    : "Email sending is temporarily unavailable. Please try again later."
                    ));
        }
        return ResponseEntity.ok(Map.of(
                "message",
                "If an account exists for that address, reset instructions will be sent to its registered email."
        ));
    }

    @PostMapping("/verify-reset-code")
    public ResponseEntity<?> verifyResetCode(
            @RequestBody Map<String, Object> request,
            HttpServletRequest httpRequest
    ) {
        String acceptLanguage = httpRequest == null
                ? null : httpRequest.getHeader(HttpHeaders.ACCEPT_LANGUAGE);
        if (!allowRequest("verify-reset:ip:" + clientIp(httpRequest), 10)) {
            return rateLimitedResponse("/api/auth/verify-reset-code", httpRequest);
        }
        String email = request.get("email") != null ? request.get("email").toString().trim() : "";
        String resetToken = request.get("resetToken") != null
                ? request.get("resetToken").toString().trim() : "";
        if (email.isEmpty() || !resetToken.matches("^\\d{6}$")) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(ApiErrorResponse.invalidResetCode(acceptLanguage));
        }
        Optional<String> grantOpt = authService.verifyResetCode(email, resetToken);
        if (grantOpt.isEmpty()) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(ApiErrorResponse.invalidResetCode(acceptLanguage));
        }
        return ResponseEntity.ok(Map.of(
                "resetGrantToken", grantOpt.get(),
                "expiresInSeconds", 600));
    }

    @PostMapping("/reset-password")
    public ResponseEntity<?> resetPassword(
            @RequestBody Map<String, Object> request,
            HttpServletRequest httpRequest
    ) {
        if (!allowRequest("reset:ip:" + clientIp(httpRequest), 5)) {
            return rateLimitedResponse("/api/auth/reset-password", httpRequest);
        }
        String acceptLanguage = httpRequest == null ? null : httpRequest.getHeader(HttpHeaders.ACCEPT_LANGUAGE);
        String resetGrantToken = request.get("resetGrantToken") != null
                ? request.get("resetGrantToken").toString().trim() : "";
        String newPassword = request.get("newPassword") != null ? request.get("newPassword").toString() : "";

        if (newPassword.length() < 6) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(ApiErrorResponse.passwordTooShort(acceptLanguage));
        }
        if (resetGrantToken.isEmpty()) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(ApiErrorResponse.invalidResetGrant(acceptLanguage));
        }
        boolean updated = authService.resetPasswordWithGrant(resetGrantToken, newPassword);
        if (!updated) {
            return ResponseEntity.status(HttpStatus.BAD_REQUEST)
                    .body(ApiErrorResponse.invalidResetGrant(acceptLanguage));
        }
        return ResponseEntity.ok(Map.of("message", "Password has been reset successfully."));
    }

    @PutMapping("/settings")
    public ResponseEntity<?> updateSettings(
            @RequestHeader(value = "Authorization", required = false) String authHeader,
            @RequestBody Map<String, Object> request
    ) {
        if (authHeader == null || !authHeader.startsWith("Bearer ")) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }
        String token = authHeader.substring(7).trim();
        Long userId = authService.parseUserIdFromToken(token).orElse(null);
        if (userId == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }

        try {
            String username = request.containsKey("username") && request.get("username") != null
                    ? request.get("username").toString() : null;
            String email = request.containsKey("email") && request.get("email") != null
                    ? request.get("email").toString() : null;
            String birthday = request.containsKey("birthday") && request.get("birthday") != null
                    ? request.get("birthday").toString() : null;
            String currency = request.containsKey("currency") && request.get("currency") != null
                    ? request.get("currency").toString() : null;
            String timezone = request.containsKey("timezone") && request.get("timezone") != null
                    ? request.get("timezone").toString() : null;
            String language = request.containsKey("language") && request.get("language") != null
                    ? request.get("language").toString() : null;
            String appIconStyle = request.containsKey("appIconStyle") && request.get("appIconStyle") != null
                    ? request.get("appIconStyle").toString() : null;
            Boolean enableTodoList = request.get("enableTodoList") instanceof Boolean b1 ? b1 : null;
            Boolean enablePayroll = request.get("enablePayroll") instanceof Boolean b2 ? b2 : null;
            Boolean enableNotifications = request.get("enableNotifications") instanceof Boolean b3 ? b3 : null;
            Boolean showBirthdayAge = request.get("showBirthdayAge") instanceof Boolean b4 ? b4 : null;
            Boolean setupComplete = request.get("setupComplete") instanceof Boolean b5 ? b5 : null;

            User updated = authService.updateUserSettings(
                    userId, username, email, birthday, currency, timezone, language,
                    enableTodoList, enablePayroll, enableNotifications, showBirthdayAge, setupComplete,
                    appIconStyle
            );
            if (request.containsKey("seasonalEventCountries")) {
                updated = authService.saveSeasonalEventCountries(
                        updated, parseSeasonalCountries(request.get("seasonalEventCountries")));
            }
            return ResponseEntity.ok(buildAuthResponse(token, updated));
        } catch (IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(Map.of("error", e.getMessage()));
        }
    }

    private String parseSeasonalCountries(Object value) {
        if (value == null) {
            return null;
        }
        List<?> values;
        if (value instanceof List<?> list) {
            values = list;
        } else if (value instanceof String countries) {
            values = countries.isBlank() ? List.of() : List.of(countries.split(",", -1));
        } else {
            throw new IllegalArgumentException(
                    "seasonalEventCountries must be a list or comma-separated string");
        }
        Set<String> valid = Set.of("JP", "US", "GB", "KR", "AU");
        List<String> countries = values.stream().map(Object::toString).map(String::trim)
                .map(String::toUpperCase).distinct().toList();
        if (!valid.containsAll(countries)) {
            throw new IllegalArgumentException("Unsupported seasonal event country");
        }
        return String.join(",", countries);
    }

    @PostMapping("/change-password")
    public ResponseEntity<?> changePassword(
            @RequestHeader(value = "Authorization", required = false) String authHeader,
            @RequestBody Map<String, Object> request
    ) {
        if (authHeader == null || !authHeader.startsWith("Bearer ")) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }
        String token = authHeader.substring(7).trim();
        Long userId = authService.parseUserIdFromToken(token).orElse(null);
        if (userId == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }

        String currentPassword = request.get("currentPassword") != null ? request.get("currentPassword").toString() : "";
        String newPassword = request.get("newPassword") != null ? request.get("newPassword").toString() : "";
        if (newPassword.length() < 6) {
            return ResponseEntity.badRequest().body(Map.of("error", "New password must be at least 6 characters"));
        }

        boolean changed = authService.changePassword(userId, currentPassword, newPassword);
        if (!changed) {
            return ResponseEntity.badRequest().body(Map.of("error", "Current password is incorrect"));
        }
        return ResponseEntity.ok(Map.of("message", "Password changed successfully."));
    }

    @DeleteMapping("/account")
    public ResponseEntity<?> deleteAccount(
            @RequestHeader(value = "Authorization", required = false) String authHeader,
            @RequestBody Map<String, Object> request
    ) {
        if (authHeader == null || !authHeader.startsWith("Bearer ")) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }
        String token = authHeader.substring(7).trim();
        Long userId = authService.parseUserIdFromToken(token).orElse(null);
        if (userId == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }
        String password = request.get("password") != null ? request.get("password").toString() : "";
        if (password.isEmpty()) {
            return ResponseEntity.badRequest().body(Map.of("error", "Please enter your password to confirm deletion"));
        }

        boolean deleted = authService.deleteAccount(userId, password);
        if (!deleted) {
            return ResponseEntity.badRequest().body(Map.of("error", "Password is incorrect"));
        }
        return ResponseEntity.ok(Map.of("message", "Account deleted."));
    }
}
