package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertInstanceOf;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.verify;

import java.util.Map;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;

@ExtendWith(MockitoExtension.class)
class AuthControllerTest {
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
        verify(authService).initiatePasswordReset(email);
    }

    @Test
    void forgotPasswordSurfacesMailDeliveryFailures() {
        String email = "person@example.com";
        doThrow(new AuthService.PasswordResetDeliveryException("delivery failed"))
                .when(authService)
                .initiatePasswordReset(email);

        ResponseEntity<?> response = authController.forgotPassword(Map.of("email", email));

        assertEquals(HttpStatus.INTERNAL_SERVER_ERROR, response.getStatusCode());
        Map<?, ?> body = assertInstanceOf(Map.class, response.getBody());
        assertEquals(
                "Failed to send the password reset email. Please check the email provider configuration and try again.",
                body.get("error"));
    }
}
