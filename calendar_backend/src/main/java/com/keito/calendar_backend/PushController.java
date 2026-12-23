package com.keito.calendar_backend;

import java.util.Map;
import java.util.Optional;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/push")
public class PushController {
    private final AuthService authService;
    private final UserRepository userRepository;
    private final PushSubscriptionRepository subscriptionRepository;
    private final String vapidPublicKey;
    @org.springframework.beans.factory.annotation.Autowired(required = false)
    private WebPushService webPushService;

    private void notifyPushCacheDirty() {
        if (webPushService != null) webPushService.markDirty();
    }

    public PushController(
            AuthService authService,
            UserRepository userRepository,
            PushSubscriptionRepository subscriptionRepository,
            @Value("${app.vapid.public-key:}") String vapidPublicKey
    ) {
        this.authService = authService;
        this.userRepository = userRepository;
        this.subscriptionRepository = subscriptionRepository;
        this.vapidPublicKey = vapidPublicKey;
    }

    private Optional<User> authenticatedUser(String authHeader) {
        if (authHeader == null || !authHeader.startsWith("Bearer ")) return Optional.empty();
        return authService.parseUserIdFromToken(authHeader.substring(7))
                .flatMap(userRepository::findById);
    }

    @GetMapping("/vapid-public-key")
    public ResponseEntity<?> getVapidPublicKey(
            @RequestHeader(value = "Authorization", required = false) String authHeader
    ) {
        if (authenticatedUser(authHeader).isEmpty()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }
        return ResponseEntity.ok(Map.of("publicKey", vapidPublicKey));
    }

    @PostMapping("/subscribe")
    public ResponseEntity<?> subscribe(
            @RequestHeader(value = "Authorization", required = false) String authHeader,
            @RequestBody Map<String, String> request
    ) {
        Optional<User> user = authenticatedUser(authHeader);
        String endpoint = request.get("endpoint");
        String p256dh = request.get("p256dh");
        String auth = request.get("auth");
        if (user.isEmpty()) return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        if (endpoint == null || endpoint.isBlank() || p256dh == null || p256dh.isBlank()
                || auth == null || auth.isBlank()) {
            return ResponseEntity.badRequest().body(Map.of("error", "Invalid push subscription"));
        }
        PushSubscription subscription = subscriptionRepository.findByEndpoint(endpoint)
                .orElseGet(PushSubscription::new);
        subscription.setUserId(user.get().getId());
        subscription.setEndpoint(endpoint);
        subscription.setP256dh(p256dh);
        subscription.setAuth(auth);
        subscriptionRepository.save(subscription);
        notifyPushCacheDirty();
        return ResponseEntity.ok(Map.of("subscribed", true));
    }

    @DeleteMapping("/subscribe")
    public ResponseEntity<?> unsubscribe(
            @RequestHeader(value = "Authorization", required = false) String authHeader,
            @RequestParam String endpoint
    ) {
        Optional<User> user = authenticatedUser(authHeader);
        if (user.isEmpty()) return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        subscriptionRepository.deleteByEndpointAndUserId(endpoint, user.get().getId());
        notifyPushCacheDirty();
        return ResponseEntity.noContent().build();
    }
}
