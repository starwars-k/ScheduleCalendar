package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.util.Optional;
import java.util.Properties;

import jakarta.mail.Session;
import jakarta.mail.internet.MimeMessage;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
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
        when(mailSenderProvider.getIfAvailable()).thenReturn(mailSender);
        when(mailSender.createMimeMessage())
                .thenReturn(new MimeMessage(Session.getInstance(new Properties())));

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
    void sendsResetCodeToRegisteredEmailUsingSmtp() {
        authService.initiatePasswordReset(EMAIL);

        verify(mailSender).send(any(MimeMessage.class));
    }

    @Test
    void propagatesSmtpDeliveryFailure() {
        doThrow(new MailSendException("SMTP unavailable"))
                .when(mailSender)
                .send(any(MimeMessage.class));

        assertThrows(
                AuthService.PasswordResetDeliveryException.class,
                () -> authService.initiatePasswordReset(EMAIL));
    }
}
