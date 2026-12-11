package com.keito.calendar_backend;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Map;
import nl.martijndwars.webpush.Notification;
import nl.martijndwars.webpush.PushService;
import org.apache.http.HttpResponse;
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
    private final ObjectMapper objectMapper;
    private final String publicKey;
    private final String privateKey;
    private final String subject;

    public WebPushService(
            EventRepository eventRepository,
            PushSubscriptionRepository subscriptionRepository,
            ObjectMapper objectMapper,
            @Value("${app.vapid.public-key:}") String publicKey,
            @Value("${app.vapid.private-key:}") String privateKey,
            @Value("${app.vapid.subject:mailto:admin@schedulecalendar.app}") String subject
    ) {
        this.eventRepository = eventRepository;
        this.subscriptionRepository = subscriptionRepository;
        this.objectMapper = objectMapper;
        this.publicKey = publicKey;
        this.privateKey = privateKey;
        this.subject = subject;
    }

    @Scheduled(fixedRate = 60000)
    @Transactional
    public void sendDueNotifications() {
        if (publicKey.isBlank() || privateKey.isBlank()) return;
        LocalDateTime now = LocalDateTime.now(ZoneOffset.UTC);
        for (DailyEvent event : eventRepository.findByIsNotificationEnabledTrueAndNotifiedAtIsNullAndStartTimeIsNotNull()) {
            LocalDateTime reminder = event.getStartTime().minusMinutes(event.getNotificationMinutesBefore());
            if (reminder.isBefore(now.minusMinutes(2)) || reminder.isAfter(now)) continue;
            sendEventNotification(event);
            event.setNotifiedAt(now);
            eventRepository.save(event);
        }
    }

    private void sendEventNotification(DailyEvent event) {
        List<PushSubscription> subscriptions = subscriptionRepository.findByUserId(event.getUserId());
        if (subscriptions.isEmpty()) return;
        try {
            PushService pushService = new PushService(publicKey, privateKey, subject);
            String payload = objectMapper.writeValueAsString(Map.of(
                    "title", event.getTitle(),
                    "body", TIME_FORMAT.format(event.getStartTime()),
                    "url", "/"
            ));
            for (PushSubscription subscription : subscriptions) {
                try {
                    HttpResponse response = pushService.send(new Notification(
                            subscription.getEndpoint(),
                            subscription.getP256dh(),
                            subscription.getAuth(),
                            payload
                    ));
                    int status = response.getStatusLine().getStatusCode();
                    if (status == 404 || status == 410) {
                        subscriptionRepository.delete(subscription);
                    }
                } catch (Exception exception) {
                    logger.warn("Failed to send push notification to endpoint {}", subscription.getEndpoint(), exception);
                }
            }
        } catch (Exception exception) {
            logger.warn("Failed to prepare push notification for event {}", event.getId(), exception);
        }
    }
}
