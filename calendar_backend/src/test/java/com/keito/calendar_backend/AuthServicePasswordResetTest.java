package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.Optional;
import java.util.Properties;

import jakarta.mail.Session;
import jakarta.mail.internet.MimeMessage;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.mail.MailSendException;
import org.springframework.mail.javamail.JavaMailSender;
import com.fasterxml.jackson.databind.ObjectMapper;

@ExtendWith(MockitoExtension.class)
class AuthServicePasswordResetTest {
    private static final String EMAIL = "person@example.com";

    @Mock
    private UserRepository userRepository;

    @Mock
    private EventRepository eventRepository;

    @Mock
    private ObjectProvider<JavaMailSender> mailSenderProvider;

    @Mock
    private JavaMailSender mailSender;

    private AuthService authService;

    @BeforeEach
    void setUp() throws Exception {
        User user = new User("person", "password-hash");
        user.setId(42L);
        user.setEmail(EMAIL);
        when(userRepository.findByEmail(EMAIL)).thenReturn(Optional.of(user));

        authService = new AuthService(
                userRepository,
                eventRepository,
                mailSenderProvider,
                new ObjectMapper(),
                "test-secret",
                "smtp.example.com",
                "",
                "calendar@example.com");
    }

    @Test
    void sendsResetCodeToRegisteredEmailUsingSmtp() throws Exception {
        configureSmtpSender();

        authService.initiatePasswordReset(EMAIL);

        verify(mailSender).send(any(MimeMessage.class));
    }

    @Test
    void propagatesSmtpDeliveryFailure() throws Exception {
        configureSmtpSender();
        doThrow(new MailSendException("SMTP unavailable"))
                .when(mailSender)
                .send(any(MimeMessage.class));

        assertThrows(
                AuthService.PasswordResetDeliveryException.class,
                () -> authService.initiatePasswordReset(EMAIL));
    }

    @Test
    void sendsResetEmailThroughResendWhenConfigured() throws Exception {
        HttpClient resendHttpClient = mock(HttpClient.class);
        HttpResponse<Void> response = mock(HttpResponse.class);
        when(response.statusCode()).thenReturn(202);
        when(resendHttpClient.<Void>send(any(HttpRequest.class), any())).thenReturn(response);
        AuthService service = createService(
                "smtp.example.com",
                " resend-api-key ",
                " calendar@example.com ",
                resendHttpClient);

        service.initiatePasswordReset(EMAIL);

        ArgumentCaptor<HttpRequest> requestCaptor = ArgumentCaptor.forClass(HttpRequest.class);
        verify(resendHttpClient).<Void>send(requestCaptor.capture(), any());
        HttpRequest request = requestCaptor.getValue();
        assertEquals(URI.create("https://api.resend.com/emails"), request.uri());
        assertEquals("POST", request.method());
        assertEquals(
                "Bearer resend-api-key",
                request.headers().firstValue("Authorization").orElseThrow());
        assertTrue(request.bodyPublisher().orElseThrow().contentLength() > 0);
        verify(mailSender, never()).send(any(MimeMessage.class));
    }

    @Test
    void fallsBackToSmtpWhenResendRejectsEmail() throws Exception {
        configureSmtpSender();
        HttpClient resendHttpClient = mock(HttpClient.class);
        HttpResponse<Void> response = mock(HttpResponse.class);
        when(response.statusCode()).thenReturn(503);
        when(resendHttpClient.<Void>send(any(HttpRequest.class), any())).thenReturn(response);
        AuthService service = createService(
                "smtp.example.com",
                "resend-api-key",
                "calendar@example.com",
                resendHttpClient);

        service.initiatePasswordReset(EMAIL);

        verify(mailSender).send(any(MimeMessage.class));
    }

    @Test
    void fallsBackToSmtpWhenResendRequestFails() throws Exception {
        configureSmtpSender();
        HttpClient resendHttpClient = mock(HttpClient.class);
        when(resendHttpClient.<Void>send(any(HttpRequest.class), any()))
                .thenThrow(new IOException("Network unavailable"));
        AuthService service = createService(
                "smtp.example.com",
                "resend-api-key",
                "calendar@example.com",
                resendHttpClient);

        service.initiatePasswordReset(EMAIL);

        verify(mailSender).send(any(MimeMessage.class));
    }

    @Test
    void preservesResendFailureWhenSmtpFallbackAlsoFails() throws Exception {
        configureSmtpSender();
        HttpClient resendHttpClient = mock(HttpClient.class);
        HttpResponse<Void> response = mock(HttpResponse.class);
        when(response.statusCode()).thenReturn(503);
        when(resendHttpClient.<Void>send(any(HttpRequest.class), any())).thenReturn(response);
        doThrow(new MailSendException("SMTP unavailable"))
                .when(mailSender)
                .send(any(MimeMessage.class));
        AuthService service = createService(
                "smtp.example.com",
                "resend-api-key",
                "calendar@example.com",
                resendHttpClient);

        AuthService.PasswordResetDeliveryException exception = assertThrows(
                AuthService.PasswordResetDeliveryException.class,
                () -> service.initiatePasswordReset(EMAIL));

        assertEquals(1, exception.getSuppressed().length);
        assertTrue(exception.getSuppressed()[0].getMessage().contains("Resend rejected"));
    }

    @Test
    void failsClearlyWhenNoEmailProviderIsConfigured() {
        AuthService service = createService(null, " ", " ", mock(HttpClient.class));

        AuthService.PasswordResetDeliveryException exception = assertThrows(
                AuthService.PasswordResetDeliveryException.class,
                () -> service.initiatePasswordReset(EMAIL));

        assertTrue(exception.getMessage().contains("MAIL_HOST"));
        verify(mailSender, never()).send(any(MimeMessage.class));
    }

    private void configureSmtpSender() throws Exception {
        when(mailSenderProvider.getIfAvailable()).thenReturn(mailSender);
        when(mailSender.createMimeMessage())
                .thenReturn(new MimeMessage(Session.getInstance(new Properties())));
    }

    private AuthService createService(
            String mailHost,
            String resendApiKey,
            String mailFrom,
            HttpClient httpClient) {
        return new AuthService(
                userRepository,
                eventRepository,
                mailSenderProvider,
                new ObjectMapper(),
                "test-secret",
                mailHost,
                resendApiKey,
                mailFrom,
                httpClient);
    }
}
