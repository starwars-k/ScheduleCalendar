package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertInstanceOf;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.when;
import static org.mockito.Mockito.verify;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doNothing;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.spy;
import static org.mockito.Mockito.doReturn;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.isNull;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.util.Map;
import java.util.List;
import java.util.Set;
import java.net.http.HttpClient;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.mail.javamail.JavaMailSender;
import jakarta.servlet.http.HttpServletRequest;
import org.mockito.ArgumentCaptor;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;

@ExtendWith(MockitoExtension.class)
class AuthControllerTest {
    private final ObjectMapper objectMapper = new ObjectMapper();

    @Mock
    private AuthService authService;

    private AuthController authController;

    @BeforeEach
    void setUp() {
        authController = new AuthController(authService);
    }

    @Test
    void forgotPasswordDoesNotReturnResetCode() {
        String email = "person@example.com";

        ResponseEntity<?> response = authController.forgotPassword(Map.of("email", email));

        assertEquals(HttpStatus.OK, response.getStatusCode());
        Map<?, ?> body = assertInstanceOf(Map.class, response.getBody());
        assertFalse(body.containsKey("resetToken"));
        assertFalse(body.containsKey("token"));
        verify(authService).initiatePasswordReset(email, "en");
    }

    @Test
    void forgotPasswordPassesJapaneseAcceptLanguage() {
        String email = "person@example.com";

        ResponseEntity<?> response = authController.forgotPassword(
                Map.of("email", email),
                "ja-JP");

        assertEquals(HttpStatus.OK, response.getStatusCode());
        verify(authService).initiatePasswordReset(eq(email), eq("ja-JP"));
    }

    @Test
    void forgotPasswordSurfacesMailDeliveryFailures() {
        String email = "person@example.com";
        doThrow(new AuthService.PasswordResetDeliveryException("delivery failed"))
                .when(authService)
                .initiatePasswordReset(email, "en");

        ResponseEntity<?> response = authController.forgotPassword(Map.of("email", email));

        assertEquals(HttpStatus.INTERNAL_SERVER_ERROR, response.getStatusCode());
        Map<?, ?> body = assertInstanceOf(Map.class, response.getBody());
        assertEquals(
                "Failed to send the password reset email. Please check the email provider configuration and try again.",
                body.get("error"));
    }

    @Test
    void registerResponseContainsOnlyAccountAndSettingsFields() throws Exception {
        User user = new User("person", "internal-password-hash");
        user.setId(7L);
        user.setEmail("person@example.com");
        when(authService.register("person", "person@example.com", "password", "en"))
                .thenReturn(user);
        when(authService.generateToken(7L)).thenReturn("signed-token");

        ResponseEntity<?> response = authController.register(Map.of(
                "username", "person",
                "email", "person@example.com",
                "password", "password"));

        assertEquals(HttpStatus.CREATED, response.getStatusCode());
        Map<?, ?> body = assertInstanceOf(Map.class, response.getBody());
        assertEquals(Set.of(
                "token",
                "username",
                "email",
                "birthday",
                "currency",
                "userId",
                "timezone",
                "language",
                "seasonalEventCountries",
                "enableTodoList",
                "enablePayroll",
                "enableNotifications",
                "showBirthdayAge",
                "taxEnabled",
                "taxRatePercent",
                "fixedMonthlyDeduction",
                "payrollTargetAmount",
                "payrollTargetPeriod",
                "monthlyPayrollTarget",
                "yearlyPayrollTarget",
                "setupComplete"), body.keySet());

        String json = objectMapper.writeValueAsString(body);
        assertFalse(json.contains("internal-password-hash"));
        assertFalse(json.contains("passwordHash"));
        assertFalse(json.contains("DailyEvent"));
        assertFalse(json.contains("TodoItem"));
        assertFalse(json.contains("Job"));
        assertFalse(json.contains("BonusPay"));
    }

    @Test
    void registerPersistsExplicitSeasonalCountries() {
        User user = new User("person", "internal-password-hash");
        user.setId(7L);
        when(authService.register("person", "person@example.com", "password", "en"))
                .thenReturn(user);
        when(authService.saveSeasonalEventCountries(user, "JP,US")).thenReturn(user);
        when(authService.generateToken(7L)).thenReturn("signed-token");

        ResponseEntity<?> response = authController.register(Map.of(
                "username", "person",
                "email", "person@example.com",
                "password", "password",
                "seasonalEventCountries", List.of("JP", "US")));

        assertEquals(HttpStatus.CREATED, response.getStatusCode());
        verify(authService).saveSeasonalEventCountries(user, "JP,US");
    }

    @Test
    void resetPasswordRequiresGrantAndForwardsIt() {
        HttpServletRequest request = mock(HttpServletRequest.class);
        when(request.getHeader("X-Forwarded-For")).thenReturn(null);
        when(request.getRemoteAddr()).thenReturn("127.0.0.1");
        when(authService.resetPasswordWithGrant("grant-token", "newpass"))
                .thenReturn(true);

        ResponseEntity<?> missingEmail = authController.resetPassword(
                Map.of("newPassword", "newpass"), request);
        assertEquals(HttpStatus.BAD_REQUEST, missingEmail.getStatusCode());

        ResponseEntity<?> response = authController.resetPassword(
                Map.of("resetGrantToken", "grant-token",
                        "newPassword", "newpass"),
                request);
        assertEquals(HttpStatus.OK, response.getStatusCode());
        verify(authService).resetPasswordWithGrant("grant-token", "newpass");
    }

    @Test
    void generateResetCodeProducesSixDigits() {
        AuthService service = createAuthService();
        for (int i = 0; i < 20; i++) {
            assertEquals(true, service.generateResetCode().matches("^\\d{6}$"));
        }
    }

    @Test
    void resetCodeIsSingleUseAndThreeFailuresInvalidateIt() {
        UserRepository userRepository = mock(UserRepository.class);
        User user = new User("person", "old-hash");
        user.setEmail("person@example.com");
        when(userRepository.findByEmail("person@example.com")).thenReturn(java.util.Optional.of(user));

        AuthService service = spy(createAuthService(userRepository));
        doReturn("123456").when(service).generateResetCode();
        doReturn(1000L).when(service).currentTimeMillis();
        doNothing().when(service).sendEmail(anyString(), anyString(), anyString());

        service.initiatePasswordReset("person@example.com", "en");
        assertEquals(true, service.resetPassword("person@example.com", "123456", "newpass"));
        assertEquals(false, service.resetPassword("person@example.com", "123456", "newpass2"));
        verify(userRepository).save(user);

        doReturn("654321").when(service).generateResetCode();
        service.initiatePasswordReset("person@example.com", "en");
        assertEquals(false, service.resetPassword("person@example.com", "000000", "newpass"));
        assertEquals(false, service.resetPassword("person@example.com", "000000", "newpass"));
        assertEquals(false, service.resetPassword("person@example.com", "000000", "newpass"));
        assertEquals(false, service.resetPassword("person@example.com", "654321", "newpass"));
    }

    @Test
    void reissuedCodeReplacesOldCodeAndResetsAttempts() {
        UserRepository userRepository = mock(UserRepository.class);
        User user = new User("person", "old-hash");
        user.setEmail("person@example.com");
        when(userRepository.findByEmail("person@example.com")).thenReturn(java.util.Optional.of(user));

        AuthService service = spy(createAuthService(userRepository));
        doNothing().when(service).sendEmail(anyString(), anyString(), anyString());
        doReturn(1000L).when(service).currentTimeMillis();
        doReturn("111111").doReturn("222222").when(service).generateResetCode();

        service.initiatePasswordReset("person@example.com", "en");
        assertEquals(false, service.resetPassword("person@example.com", "000000", "newpass"));
        service.initiatePasswordReset("person@example.com", "en");
        assertEquals(false, service.resetPassword("person@example.com", "111111", "newpass"));
        assertEquals(true, service.resetPassword("person@example.com", "222222", "newpass"));
    }

    @Test
    void resetCodeExpiresAfterFifteenMinutesAndWithoutEmailFails() {
        UserRepository userRepository = mock(UserRepository.class);
        User user = new User("person", "old-hash");
        user.setEmail("person@example.com");
        when(userRepository.findByEmail("person@example.com")).thenReturn(java.util.Optional.of(user));

        AuthService service = spy(createAuthService(userRepository));
        doReturn("123456").when(service).generateResetCode();
        doReturn(1000L).when(service).currentTimeMillis();
        doNothing().when(service).sendEmail(anyString(), anyString(), anyString());
        service.initiatePasswordReset("person@example.com", "en");

        doReturn(1000L + (15 * 60 * 1000) + 1).when(service).currentTimeMillis();
        assertEquals(false, service.resetPassword(null, "123456", "newpass"));
        assertEquals(false, service.resetPassword("person@example.com", "123456", "newpass"));
    }

    @Test
    void verifyResetCodeSucceedsOnceAndRejectsReuse() {
        UserRepository userRepository = mock(UserRepository.class);
        User user = new User("person", "old-hash");
        user.setEmail("person@example.com");
        when(userRepository.findByEmail("person@example.com"))
                .thenReturn(java.util.Optional.of(user));

        AuthService service = spy(createAuthService(userRepository));
        doReturn("123456").when(service).generateResetCode();
        doReturn(1000L).when(service).currentTimeMillis();
        doNothing().when(service).sendEmail(anyString(), anyString(), anyString());
        service.initiatePasswordReset("person@example.com", "en");

        java.util.Optional<String> grant = service.verifyResetCode("person@example.com", "123456");
        assertTrue(grant.isPresent());
        assertFalse(grant.get().isBlank());
        assertEquals(java.util.Optional.empty(),
                service.verifyResetCode("person@example.com", "123456"));
    }

    @Test
    void threeFailedVerifyAttemptsInvalidateCode() {
        UserRepository userRepository = mock(UserRepository.class);
        User user = new User("person", "old-hash");
        user.setEmail("person@example.com");
        when(userRepository.findByEmail("person@example.com"))
                .thenReturn(java.util.Optional.of(user));

        AuthService service = spy(createAuthService(userRepository));
        doReturn("123456").when(service).generateResetCode();
        doReturn(1000L).when(service).currentTimeMillis();
        doNothing().when(service).sendEmail(anyString(), anyString(), anyString());
        service.initiatePasswordReset("person@example.com", "en");

        assertTrue(service.verifyResetCode("person@example.com", "000001").isEmpty());
        assertTrue(service.verifyResetCode("person@example.com", "000002").isEmpty());
        assertTrue(service.verifyResetCode("person@example.com", "000003").isEmpty());
        assertTrue(service.verifyResetCode("person@example.com", "123456").isEmpty());
    }

    @Test
    void grantRejectsShortPasswordDoesNotConsumeAndExpiresAfterTenMinutes() {
        UserRepository userRepository = mock(UserRepository.class);
        User user = new User("person", "old-hash");
        user.setEmail("person@example.com");
        when(userRepository.findByEmail("person@example.com"))
                .thenReturn(java.util.Optional.of(user));

        AuthService service = spy(createAuthService(userRepository));
        doReturn("123456").when(service).generateResetCode();
        doReturn(1000L).when(service).currentTimeMillis();
        doNothing().when(service).sendEmail(anyString(), anyString(), anyString());
        service.initiatePasswordReset("person@example.com", "en");
        String grant = service.verifyResetCode("person@example.com", "123456").orElseThrow();

        assertFalse(service.resetPasswordWithGrant(grant, "12345"));
        assertTrue(service.resetPasswordWithGrant(grant, "newpass"));
        assertFalse(service.resetPasswordWithGrant(grant, "newpass"));

        doReturn(2000L).when(service).currentTimeMillis();
        service.initiatePasswordReset("person@example.com", "en");
        String expiringGrant = service.verifyResetCode("person@example.com", "123456").orElseThrow();
        doReturn(2000L + (10 * 60 * 1000) + 1).when(service).currentTimeMillis();
        assertFalse(service.resetPasswordWithGrant(expiringGrant, "newpass"));
    }

    @Test
    void reissuingCodeInvalidatesOldUnusedGrant() {
        UserRepository userRepository = mock(UserRepository.class);
        User user = new User("person", "old-hash");
        user.setEmail("person@example.com");
        when(userRepository.findByEmail("person@example.com"))
                .thenReturn(java.util.Optional.of(user));

        AuthService service = spy(createAuthService(userRepository));
        doReturn(1000L).when(service).currentTimeMillis();
        doNothing().when(service).sendEmail(anyString(), anyString(), anyString());
        doReturn("111111").doReturn("222222").when(service).generateResetCode();

        service.initiatePasswordReset("person@example.com", "en");
        String oldGrant = service.verifyResetCode("person@example.com", "111111").orElseThrow();
        service.initiatePasswordReset("person@example.com", "en");

        assertFalse(service.resetPasswordWithGrant(oldGrant, "newpass"));
    }

    private AuthService createAuthService() {
        return createAuthService(mock(UserRepository.class));
    }

    private AuthService createAuthService(UserRepository userRepository) {
        EventRepository eventRepository = mock(EventRepository.class);
        @SuppressWarnings("unchecked")
        ObjectProvider<JavaMailSender> mailSenderProvider = mock(ObjectProvider.class);
        return new AuthService(
                userRepository,
                eventRepository,
                mailSenderProvider,
                new ObjectMapper(),
                "12345678901234567890123456789012",
                "",
                "",
                "",
                HttpClient.newHttpClient());
    }
}
