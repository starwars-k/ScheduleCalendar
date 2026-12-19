package com.keito.calendar_backend;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.security.Security;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Map;
import nl.martijndwars.webpush.Notification;
import nl.martijndwars.webpush.PushService;
import org.apache.http.HttpResponse;
import org.bouncycastle.jce.provider.BouncyCastleProvider;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

@Service
public class WebPushService {
    private static final Logger logger = LoggerFactory.getLogger(WebPushService.class);
    private static final DateTimeFormatter TIME_FORMAT = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm");
    private final EventRepository eventRepository;
    private final PushSubscriptionRepository subscriptionRepository;
    private final UserRepository userRepository;
    private final ObjectMapper objectMapper;
    private final String publicKey;
    private final String privateKey;
    private final String subject;

    public WebPushService(
            EventRepository eventRepository,
            PushSubscriptionRepository subscriptionRepository,
            UserRepository userRepository,
            ObjectMapper objectMapper,
            @Value("${app.vapid.public-key:}") String publicKey,
            @Value("${app.vapid.private-key:}") String privateKey,
            @Value("${app.vapid.subject:mailto:admin@schedulecalendar.app}") String subject
    ) {
        this.eventRepository = eventRepository;
        this.subscriptionRepository = subscriptionRepository;
        this.userRepository = userRepository;
        this.objectMapper = objectMapper;
        this.publicKey = publicKey;
        this.privateKey = privateKey;
        this.subject = subject;
        if (Security.getProvider(BouncyCastleProvider.PROVIDER_NAME) == null) {
            Security.addProvider(new BouncyCastleProvider());
        }
    }

    @Scheduled(fixedRate = 60000)
    @Transactional
    public void sendDueNotifications() {
        if (publicKey.isBlank() || privateKey.isBlank()) {
            logger.warn("Web Push skipped: VAPID keys are not configured");
            return;
        }
        LocalDateTime now = LocalDateTime.now(ZoneOffset.UTC);
        for (DailyEvent event : eventRepository.findByIsNotificationEnabledTrueAndNotifiedAtIsNull()) {
            if (event.getIsComplete()) continue;
            var user = userRepository.findById(event.getUserId());
            if (user.isEmpty() || !user.get().isEnableNotifications()) continue;
            LocalDateTime targetTime = Boolean.TRUE.equals(event.getIsTodo()) ? event.getEndTime() : event.getStartTime();
            if (targetTime == null) continue;
            LocalDateTime reminder = targetTime.minusMinutes(event.getNotificationMinutesBefore());
            if (reminder.isBefore(now.minusMinutes(15)) || reminder.isAfter(now)) continue;
            if (sendEventNotification(event, user.get(), targetTime)) {
                event.setNotifiedAt(now);
                eventRepository.save(event);
            }
        }
    }

    private boolean sendEventNotification(DailyEvent event, User user, LocalDateTime targetTimeUtc) {
        List<PushSubscription> subscriptions = subscriptionRepository.findByUserId(event.getUserId());
        if (subscriptions.isEmpty()) return false;
        try {
            PushService pushService = new PushService(publicKey, privateKey, subject);
            ZoneId timezone;
            try {
                timezone = user.getTimezone() == null
                        ? ZoneOffset.UTC
                        : ZoneId.of(user.getTimezone());
            } catch (Exception exception) {
                timezone = ZoneOffset.UTC;
            }
            String formattedTime = targetTimeUtc
                    .atZone(ZoneOffset.UTC)
                    .withZoneSameInstant(timezone)
                    .format(TIME_FORMAT);
            String payload = objectMapper.writeValueAsString(Map.of(
                    "title", event.getTitle(),
                    "body", formattedTime,
                    "url", "/"
            ));
            boolean sent = false;
            for (PushSubscription subscription : subscriptions) {
                try {
                    HttpResponse response = pushService.send(new Notification(
                            subscription.getEndpoint(),
                            subscription.getP256dh(),
                            subscription.getAuth(),
                            payload
                    ));
                    int status = response.getStatusLine().getStatusCode();
                    if (status >= 200 && status < 300) {
                        sent = true;
                    } else {
                        logger.warn("Push endpoint {} returned HTTP {}", subscription.getEndpoint(), status);
                    }
                    if (status == 404 || status == 410) {
                        subscriptionRepository.delete(subscription);
                    }
                } catch (Exception exception) {
                    logger.warn("Failed to send push notification to endpoint {}", subscription.getEndpoint(), exception);
                }
            }
            return sent;
        } catch (Exception exception) {
            logger.warn("Failed to prepare push notification for event {}", event.getId(), exception);
            return false;
        }
    }
}
