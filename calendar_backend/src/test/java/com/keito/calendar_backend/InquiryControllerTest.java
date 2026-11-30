package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.util.Map;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;

class InquiryControllerTest {
    @Test
    void successfulSubmissionReturnsOnlyPublicStatus() {
        InquiryService inquiryService = mock(InquiryService.class);
        AuthService authService = mock(AuthService.class);
        UserRepository userRepository = mock(UserRepository.class);
        User user = mock(User.class);
        InquiryRequest request = new InquiryRequest("GENERAL", "Question", "What does this setting do?");

        when(authService.parseUserIdFromToken("valid-token")).thenReturn(Optional.of(1L));
        when(userRepository.findById(1L)).thenReturn(Optional.of(user));

        InquiryController controller = new InquiryController(inquiryService, authService, userRepository);
        var response = controller.submit("Bearer valid-token", request);

        assertEquals(HttpStatus.CREATED, response.getStatusCode());
        assertEquals(Map.of("status", "submitted"), response.getBody());
        verify(inquiryService).submit(request);
    }
}
