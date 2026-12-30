package com.keito.calendar_backend;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.core.MethodParameter;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.http.server.ServerHttpRequest;
import org.springframework.http.server.ServerHttpResponse;
import org.springframework.http.server.ServletServerHttpResponse;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.web.HttpRequestMethodNotSupportedException;
import org.springframework.web.HttpMediaTypeNotSupportedException;
import org.springframework.web.HttpMediaTypeNotAcceptableException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.servlet.mvc.method.annotation.ResponseBodyAdvice;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.dao.DataAccessException;
import org.springframework.transaction.TransactionException;

import java.util.Collections;
import java.util.IdentityHashMap;
import java.util.Locale;
import java.util.Map;
import java.util.Set;

@RestControllerAdvice
public class ApiErrorAdvice implements ResponseBodyAdvice<Object> {
    private static final Logger logger = LoggerFactory.getLogger(ApiErrorAdvice.class);
    private final SecurityAlertService securityAlertService;

    public ApiErrorAdvice() {
        this(null);
    }

    @org.springframework.beans.factory.annotation.Autowired
    public ApiErrorAdvice(
            @org.springframework.beans.factory.annotation.Autowired(required = false)
            SecurityAlertService securityAlertService) {
        this.securityAlertService = securityAlertService;
    }

    @ExceptionHandler({HttpMessageNotReadableException.class, MethodArgumentNotValidException.class})
    public ResponseEntity<ApiErrorResponse> handleInvalidRequest(
            Exception exception,
            HttpServletRequest request
    ) {
        return errorResponse(HttpStatus.BAD_REQUEST, request.getHeader(HttpHeaders.ACCEPT_LANGUAGE));
    }

    @ExceptionHandler(IllegalArgumentException.class)
    public ResponseEntity<ApiErrorResponse> handleInvalidArgument(
            IllegalArgumentException exception,
            HttpServletRequest request
    ) {
        return errorResponse(HttpStatus.BAD_REQUEST, request.getHeader(HttpHeaders.ACCEPT_LANGUAGE));
    }

    @ExceptionHandler(ResponseStatusException.class)
    public ResponseEntity<ApiErrorResponse> handleResponseStatus(
            ResponseStatusException exception,
            HttpServletRequest request
    ) {
        HttpStatus status = HttpStatus.valueOf(exception.getStatusCode().value());
        String reason = exception.getReason();
        if (reason != null) {
            String lower = reason.toLowerCase(Locale.ROOT);
            if (lower.contains("email") || lower.contains("inquiry")
                    || lower.contains("holiday") || lower.contains("push")) {
                String acceptLanguage = request.getHeader(HttpHeaders.ACCEPT_LANGUAGE);
                boolean japanese = acceptLanguage != null
                        && acceptLanguage.toLowerCase(Locale.ROOT).startsWith("ja");
                String code;
                String message;
                if (lower.contains("email")) {
                    code = "EMAIL_SERVICE_UNAVAILABLE";
                    message = japanese
                            ? "メール送信が一時的に利用できません。"
                            : "Email sending is temporarily unavailable.";
                } else if (lower.contains("holiday")) {
                    code = "HOLIDAY_SERVICE_UNAVAILABLE";
                    message = japanese
                            ? "祝日情報が一時的に利用できません。"
                            : "Holiday information is temporarily unavailable.";
                } else if (lower.contains("push")) {
                    code = "PUSH_SERVICE_UNAVAILABLE";
                    message = japanese
                            ? "プッシュ通知が一時的に利用できません。"
                            : "Push notifications are temporarily unavailable.";
                } else {
                    code = "INQUIRY_SERVICE_UNAVAILABLE";
                    message = japanese
                            ? "お問い合わせ送信機能が一時的に利用できません。"
                            : "Inquiry submission is temporarily unavailable.";
                }
                return ResponseEntity.status(status).body(
                        new ApiErrorResponse(code, message));
            }
        }
        return errorResponse(status, request.getHeader(HttpHeaders.ACCEPT_LANGUAGE));
    }

    @ExceptionHandler(HttpRequestMethodNotSupportedException.class)
    public ResponseEntity<ApiErrorResponse> handleUnsupportedMethod(
            HttpServletRequest request
    ) {
        return errorResponse(HttpStatus.METHOD_NOT_ALLOWED, request.getHeader(HttpHeaders.ACCEPT_LANGUAGE));
    }

    @ExceptionHandler(HttpMediaTypeNotSupportedException.class)
    public ResponseEntity<ApiErrorResponse> handleUnsupportedMediaType(
            HttpServletRequest request
    ) {
        return errorResponse(HttpStatus.UNSUPPORTED_MEDIA_TYPE, request.getHeader(HttpHeaders.ACCEPT_LANGUAGE));
    }

    @ExceptionHandler(HttpMediaTypeNotAcceptableException.class)
    public ResponseEntity<ApiErrorResponse> handleNotAcceptable(
            HttpServletRequest request
    ) {
        return errorResponse(HttpStatus.NOT_ACCEPTABLE, request.getHeader(HttpHeaders.ACCEPT_LANGUAGE));
    }

    @ExceptionHandler(Exception.class)
    public ResponseEntity<ApiErrorResponse> handleUnexpectedError(
            Exception exception,
            HttpServletRequest request
    ) {
        ResponseEntity<ApiErrorResponse> tier2 = tier2ErrorResponse(request);
        if (tier2 != null) return tier2;
        if (isDatabaseUnavailable(exception)) {
            logger.warn("Database unavailable: {} {}", request.getMethod(), request.getRequestURI());
            ApiErrorResponse response = isDatabaseLimitReached(exception)
                    ? ApiErrorResponse.serviceLimitReached(request.getHeader(HttpHeaders.ACCEPT_LANGUAGE))
                    : ApiErrorResponse.serviceUnavailable(request.getHeader(HttpHeaders.ACCEPT_LANGUAGE));
            return ResponseEntity.status(HttpStatus.SERVICE_UNAVAILABLE)
                    .body(response);
        }
        logger.error("Unhandled API exception", exception);
        if (securityAlertService != null) {
            securityAlertService.recordServerError(
                    request.getRequestURI(), request.getMethod(), request);
        }
        return errorResponse(
                HttpStatus.INTERNAL_SERVER_ERROR,
                request.getHeader(HttpHeaders.ACCEPT_LANGUAGE));
    }

    @ExceptionHandler({DataAccessException.class, TransactionException.class})
    public ResponseEntity<ApiErrorResponse> handleDataAccessError(
            Exception exception,
            HttpServletRequest request
    ) {
        ResponseEntity<ApiErrorResponse> tier2 = tier2ErrorResponse(request);
        if (tier2 != null) return tier2;
        if (isDatabaseUnavailable(exception)) {
            logger.warn("Database unavailable: {} {}", request.getMethod(), request.getRequestURI());
            ApiErrorResponse response = isDatabaseLimitReached(exception)
                    ? ApiErrorResponse.serviceLimitReached(request.getHeader(HttpHeaders.ACCEPT_LANGUAGE))
                    : ApiErrorResponse.serviceUnavailable(request.getHeader(HttpHeaders.ACCEPT_LANGUAGE));
            return ResponseEntity.status(HttpStatus.SERVICE_UNAVAILABLE)
                    .body(response);
        }
        logger.error("Unhandled API exception", exception);
        if (securityAlertService != null) {
            securityAlertService.recordServerError(
                    request.getRequestURI(), request.getMethod(), request);
        }
        return errorResponse(
                HttpStatus.INTERNAL_SERVER_ERROR,
                request.getHeader(HttpHeaders.ACCEPT_LANGUAGE));
    }

    private ResponseEntity<ApiErrorResponse> tier2ErrorResponse(HttpServletRequest request) {
        String uri = request.getRequestURI();
        if (uri == null) return null;
        String lower = uri.toLowerCase(Locale.ROOT);
        String acceptLanguage = request.getHeader(HttpHeaders.ACCEPT_LANGUAGE);
        boolean japanese = acceptLanguage != null
                && acceptLanguage.toLowerCase(Locale.ROOT).startsWith("ja");
        if (lower.startsWith("/api/holidays")) {
            return ResponseEntity.status(HttpStatus.BAD_GATEWAY).body(new ApiErrorResponse(
                    "HOLIDAY_SERVICE_UNAVAILABLE",
                    japanese
                            ? "祝日情報が一時的に利用できません。"
                            : "Holiday information is temporarily unavailable."));
        }
        if (lower.startsWith("/api/push")) {
            return ResponseEntity.status(HttpStatus.BAD_GATEWAY).body(new ApiErrorResponse(
                    "PUSH_SERVICE_UNAVAILABLE",
                    japanese
                            ? "プッシュ通知が一時的に利用できません。"
                            : "Push notifications are temporarily unavailable."));
        }
        if (lower.startsWith("/api/inquiries") || lower.startsWith("/api/owner/inquiries")
                || lower.contains("triage")) {
            return ResponseEntity.status(HttpStatus.BAD_GATEWAY).body(new ApiErrorResponse(
                    "INQUIRY_SERVICE_UNAVAILABLE",
                    japanese
                            ? "お問い合わせ送信が一時的に利用できません。"
                            : "Inquiry submission is temporarily unavailable."));
        }
        if (lower.startsWith("/api/security-alerts")) {
            return ResponseEntity.status(HttpStatus.BAD_GATEWAY).body(new ApiErrorResponse(
                    "EMAIL_SERVICE_UNAVAILABLE",
                    japanese
                            ? "メール送信が一時的に利用できません。"
                            : "Email sending is temporarily unavailable."));
        }
        return null;
    }

    private boolean isDatabaseUnavailable(Throwable error) {
        Set<Throwable> visited = Collections.newSetFromMap(new IdentityHashMap<>());
        Throwable current = error;
        while (current != null && visited.add(current)) {
            String message = current.getMessage();
            if (message != null) {
                String lower = message.toLowerCase(Locale.ROOT);
                if (lower.contains("compute time")
                        || lower.contains("compute quota")
                        || lower.contains("exceeded the compute")
                        || lower.contains("quota exceeded")
                        || lower.contains("compute limit")
                        || lower.contains("endpoint is disabled")
                        || lower.contains("endpoint is suspended")
                        || lower.contains("your project has exceeded")
                        || lower.contains("compute allowance")
                        || lower.contains("allowance used")
                        || lower.contains("cu-hr")
                        || lower.contains("cu-hours")
                        || lower.contains("limit reached")
                        || lower.contains("hikaripool")
                        || lower.contains("connection is not available")) {
                    return true;
                }
            }
            if (current instanceof java.sql.SQLException sqlException) {
                String sqlState = sqlException.getSQLState();
                if (sqlState != null
                        && (sqlState.startsWith("08")
                        || sqlState.startsWith("53")
                        || (sqlState.startsWith("57P") && !"57P05".equals(sqlState)))) {
                    return true;
                }
            }
            String className = current.getClass().getName();
            if (className.endsWith("CannotGetJdbcConnectionException")
                    || className.endsWith("CannotCreateTransactionException")
                    || className.endsWith("JDBCConnectionException")
                    || className.endsWith("SQLTransientConnectionException")
                    || className.endsWith("TransientDataAccessResourceException")) {
                return true;
            }
            current = current.getCause();
        }
        return false;
    }

    private boolean isDatabaseLimitReached(Throwable error) {
        Set<Throwable> visited = Collections.newSetFromMap(new IdentityHashMap<>());
        Throwable current = error;
        while (current != null && visited.add(current)) {
            if (ApiErrorResponse.isLimitMessage(current.getMessage())) {
                return true;
            }
            current = current.getCause();
        }
        return false;
    }

    @Override
    public boolean supports(
            MethodParameter returnType,
            Class<? extends org.springframework.http.converter.HttpMessageConverter<?>> converterType
    ) {
        return true;
    }

    @Override
    public Object beforeBodyWrite(
            Object body,
            MethodParameter returnType,
            MediaType selectedContentType,
            Class<? extends org.springframework.http.converter.HttpMessageConverter<?>> selectedConverterType,
            ServerHttpRequest request,
            ServerHttpResponse response
    ) {
        if (response instanceof ServletServerHttpResponse servletResponse) {
            HttpServletResponse rawResponse = servletResponse.getServletResponse();
            int status = rawResponse.getStatus();
            if (body instanceof Map<?, ?> map
                    && map.containsKey("code")
                    && map.containsKey("error")) {
                return body;
            }
            if (status >= 400 && !(body instanceof ApiErrorResponse)) {
                String acceptLanguage = request.getHeaders().getFirst(HttpHeaders.ACCEPT_LANGUAGE);
                return ApiErrorResponse.forStatus(status, acceptLanguage);
            }
        }
        return body;
    }

    private ResponseEntity<ApiErrorResponse> errorResponse(HttpStatus status, String acceptLanguage) {
        return ResponseEntity.status(status)
                .body(ApiErrorResponse.forStatus(status.value(), acceptLanguage));
    }
}
