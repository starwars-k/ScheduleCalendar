package com.keito.calendar_backend;

import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.core.MethodParameter;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.http.server.ServletServerHttpResponse;
import org.springframework.http.server.ServerHttpRequest;
import org.springframework.http.server.ServerHttpResponse;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import java.util.Map;

class ApiErrorAdviceTest {
    private AuthService authService;
    private MockMvc mockMvc;

    @BeforeEach
    void setUp() {
        authService = mock(AuthService.class);
        mockMvc = MockMvcBuilders
                .standaloneSetup(new AuthController(authService))
                .setControllerAdvice(new ApiErrorAdvice())
                .build();
    }

    @Test
    void validationErrorsUseTheLocalizedStandardPayload() throws Exception {
        mockMvc.perform(post("/api/auth/register")
                        .header("Accept-Language", "ja")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"username":"x","email":"person@example.com","password":"password"}
                                """))
                .andExpect(status().isBadRequest())
                .andExpect(content().contentTypeCompatibleWith(MediaType.APPLICATION_JSON))
                .andExpect(jsonPath("$.code").value("INVALID_USERNAME"))
                .andExpect(jsonPath("$.error").value("Username must be at least 3 characters"))
                .andExpect(jsonPath("$.stackTrace").doesNotExist());
    }

    @Test
    void internalFailuresDoNotExposeExceptionDetails() throws Exception {
        when(authService.register("person", "person@example.com", "password", "en"))
                .thenThrow(new IllegalStateException("database credentials leaked"));

        mockMvc.perform(post("/api/auth/register")
                        .header("Accept-Language", "en")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"username":"person","email":"person@example.com","password":"password"}
                                """))
                .andExpect(status().isInternalServerError())
                .andExpect(jsonPath("$.code").value("REGISTRATION_FAILED"))
                .andExpect(jsonPath("$.error").value("Registration failed"))
                .andExpect(content().string(org.hamcrest.Matchers.not(
                        org.hamcrest.Matchers.containsString("database credentials leaked"))));
    }

    @Test
    void invalidCredentialsUseJapaneseMessage() {
        ApiErrorResponse response = ApiErrorResponse.invalidCredentials("ja");

        assertEquals("INVALID_CREDENTIALS", response.code());
        assertEquals("ユーザー名（またはメールアドレス）かパスワードが正しくありません。", response.error());
    }

    @Test
    void invalidCredentialsUseEnglishMessage() {
        ApiErrorResponse response = ApiErrorResponse.invalidCredentials("en");

        assertEquals("INVALID_CREDENTIALS", response.code());
        assertEquals("Username/email or password is wrong.", response.error());
    }

    @Test
    void beforeBodyWritePreservesStructured401AndSanitizesRawBody() {
        ApiErrorAdvice advice = new ApiErrorAdvice();
        MethodParameter returnType = mock(MethodParameter.class);
        ServerHttpRequest request = mock(ServerHttpRequest.class);
        HttpHeaders headers = new HttpHeaders();
        headers.set(HttpHeaders.ACCEPT_LANGUAGE, "ja");
        when(request.getHeaders()).thenReturn(headers);

        MockHttpServletResponse servletResponse = new MockHttpServletResponse();
        servletResponse.setStatus(401);
        ServerHttpResponse response = new ServletServerHttpResponse(servletResponse);

        ApiErrorResponse invalidCredentials = ApiErrorResponse.invalidCredentials("ja");
        Object preserved = advice.beforeBodyWrite(
                invalidCredentials, returnType, MediaType.APPLICATION_JSON,
                null, request, response);
        assertSame(invalidCredentials, preserved);

        Object sanitized = advice.beforeBodyWrite(
                Map.of("error", "raw"), returnType, MediaType.APPLICATION_JSON,
                null, request, response);
        assertEquals(ApiErrorResponse.forStatus(401, "ja"), sanitized);
    }

    @Test
    void resetErrorFactoriesUseExactLocalizedPayloads() {
        assertEquals("INVALID_RESET_CODE", ApiErrorResponse.invalidResetCode("ja").code());
        assertEquals("確認コードが無効・期限切れ、または3回誤入力されたため無効化されています。コードを再送信してください。",
                ApiErrorResponse.invalidResetCode("ja").error());
        assertEquals("Invalid, expired, or invalidated reset code (3 failed attempts). Please request a new code.",
                ApiErrorResponse.invalidResetCode("en").error());

        assertEquals("INVALID_RESET_GRANT", ApiErrorResponse.invalidResetGrant("ja").code());
        assertEquals("認証の有効期限が切れています。もう一度リセットコードを認証してください。",
                ApiErrorResponse.invalidResetGrant("ja").error());
        assertEquals("Your reset verification session has expired. Please verify a new reset code.",
                ApiErrorResponse.invalidResetGrant("en").error());

        assertEquals("PASSWORD_TOO_SHORT", ApiErrorResponse.passwordTooShort("ja").code());
        assertEquals("新しいパスワードは6文字以上で入力してください。",
                ApiErrorResponse.passwordTooShort("ja").error());
        assertEquals("New password must be at least 6 characters.",
                ApiErrorResponse.passwordTooShort("en").error());
    }

    @Test
    void beforeBodyWritePreservesResetErrorAndSanitizesRaw400() {
        ApiErrorAdvice advice = new ApiErrorAdvice();
        MethodParameter returnType = mock(MethodParameter.class);
        ServerHttpRequest request = mock(ServerHttpRequest.class);
        HttpHeaders headers = new HttpHeaders();
        headers.set(HttpHeaders.ACCEPT_LANGUAGE, "ja");
        when(request.getHeaders()).thenReturn(headers);
        MockHttpServletResponse servletResponse = new MockHttpServletResponse();
        servletResponse.setStatus(400);
        ServerHttpResponse response = new ServletServerHttpResponse(servletResponse);

        ApiErrorResponse resetError = ApiErrorResponse.invalidResetCode("ja");
        assertSame(resetError, advice.beforeBodyWrite(
                resetError, returnType, MediaType.APPLICATION_JSON, null, request, response));
        assertEquals(ApiErrorResponse.forStatus(400, "ja"), advice.beforeBodyWrite(
                Map.of("error", "raw"), returnType, MediaType.APPLICATION_JSON, null, request, response));
    }
}
