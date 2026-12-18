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
        logger.error("Unhandled API exception", exception);
        if (securityAlertService != null) {
            securityAlertService.recordServerError(
                    request.getRequestURI(), request.getMethod(), request);
        }
        return errorResponse(
                HttpStatus.INTERNAL_SERVER_ERROR,
                request.getHeader(HttpHeaders.ACCEPT_LANGUAGE));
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
