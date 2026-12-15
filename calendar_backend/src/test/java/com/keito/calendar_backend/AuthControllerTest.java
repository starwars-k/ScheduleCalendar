package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertInstanceOf;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.when;
import static org.mockito.Mockito.verify;
import static org.mockito.ArgumentMatchers.eq;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.util.Map;
import java.util.List;
import java.util.Set;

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
}
