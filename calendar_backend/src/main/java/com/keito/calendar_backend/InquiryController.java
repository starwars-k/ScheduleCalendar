package com.keito.calendar_backend;

import java.util.Map;
import java.util.Optional;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/inquiries")
public class InquiryController {
    private final InquiryService inquiryService;
    private final AuthService authService;
    private final UserRepository userRepository;

    public InquiryController(
            InquiryService inquiryService,
            AuthService authService,
            UserRepository userRepository
    ) {
        this.inquiryService = inquiryService;
        this.authService = authService;
        this.userRepository = userRepository;
    }

    @PostMapping
    public ResponseEntity<?> submit(
            @RequestHeader(value = "Authorization", required = false) String authHeader,
            @RequestHeader(value = "Accept-Language", required = false) String acceptLanguage,
            @RequestBody InquiryRequest request
    ) {
        Optional<User> user = getAuthenticatedUser(authHeader);
        if (user.isEmpty()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }

        try {
            inquiryService.submit(request);
            return ResponseEntity.status(HttpStatus.CREATED).body(Map.of("status", "submitted"));
        } catch (IllegalArgumentException e) {
            return ResponseEntity.badRequest().body(Map.of("error", e.getMessage()));
        } catch (InquiryService.InquiryServiceException e) {
            boolean japanese = acceptLanguage != null
                    && acceptLanguage.toLowerCase(java.util.Locale.ROOT).startsWith("ja");
            return ResponseEntity.status(e.getStatus()).body(Map.of(
                    "code", "INQUIRY_SERVICE_UNAVAILABLE",
                    "error", japanese
                            ? "お問い合わせ送信機能が一時的に利用できません。"
                            : "Inquiry submission is temporarily unavailable."));
        }
    }

    private Optional<User> getAuthenticatedUser(String authHeader) {
        if (authHeader == null || !authHeader.startsWith("Bearer ")) {
            return Optional.empty();
        }
        return authService.parseUserIdFromToken(authHeader.substring(7).trim())
                .flatMap(userRepository::findById);
    }
}
