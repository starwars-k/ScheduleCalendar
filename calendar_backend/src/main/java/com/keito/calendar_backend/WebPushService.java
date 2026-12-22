package com.keito.calendar_backend;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.security.Security;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import java.util.concurrent.ConcurrentHashMap;
import nl.martijndwars.webpush.Notification;
import nl.martijndwars.webpush.PushService;
import org.apache.http.HttpResponse;
import org.bouncycastle.jce.provider.BouncyCastleProvider;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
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
    private final ConcurrentHashMap<String, Instant> sentOffsets = new ConcurrentHashMap<>();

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

    public void invalidateEventOffsets(Long eventId) {
        if (eventId == null) return;
        String prefix = eventId + ":";
        sentOffsets.entrySet().removeIf(entry -> entry.getKey().startsWith(prefix));
    }

    @Scheduled(fixedRate = 60000)
    public void sendDueNotifications() {
        if (publicKey.isBlank() || privateKey.isBlank()) {
            logger.warn("Web Push skipped: VAPID keys are not configured");
            return;
        }
        if (subscriptionRepository.count() == 0) {
            logger.info("Web Push scheduled tick end utc={} candidates=0 skipped=0 sent=0 reason=no subscriptions", LocalDateTime.now(ZoneOffset.UTC));
            return;
        }
        LocalDateTime now = LocalDateTime.now(ZoneOffset.UTC);
        logger.info("Web Push scheduled tick start utc={}", now);
        Instant cutoff = Instant.now().minus(java.time.Duration.ofHours(24));
        sentOffsets.entrySet().removeIf(entry -> entry.getValue().isBefore(cutoff));
        Set<String> sentInTick = new HashSet<>();
        int skippedCount = 0;
        int sentCount = 0;
        LocalDateTime windowStart = now.minusDays(31);
        LocalDateTime windowEnd = now.plusDays(31);
        List<DailyEvent> candidates = eventRepository.findNotificationCandidatesInWindow(windowStart, windowEnd);
        int candidateCount = candidates.size();
        if (candidates.isEmpty()) {
            logger.info("Web Push scheduled tick end candidates=0 skipped=0 sent=0");
            return;
        }

        Set<Long> userIds = new HashSet<>();
        for (DailyEvent event : candidates) {
            if (!event.getIsComplete() && event.getUserId() != null) {
                userIds.add(event.getUserId());
            }
        }
        Map<Long, User> usersById = new HashMap<>();
        if (!userIds.isEmpty()) {
            for (User user : userRepository.findAllById(userIds)) {
                usersById.put(user.getId(), user);
            }
        }

        for (DailyEvent event : candidates) {
            if (event.getIsComplete()) {
                skippedCount++;
                continue;
            }
            User user = usersById.get(event.getUserId());
            if (user == null || !user.isEnableNotifications()) {
                skippedCount++;
                continue;
            }
            LocalDateTime targetTime = Boolean.TRUE.equals(event.getIsTodo()) ? event.getEndTime() : event.getStartTime();
            if (targetTime == null) {
                logger.debug("Web Push skip eventId={} offset=unknown reason=no target time", event.getId());
                skippedCount++;
                continue;
            }

            List<Integer> notificationTimes = event.getNotificationTimes();
            if (notificationTimes == null || notificationTimes.isEmpty()) {
                notificationTimes = List.of(event.getNotificationMinutesBefore());
            }
            List<Integer> offsets = new ArrayList<>(new TreeSet<>(notificationTimes));
            boolean anySent = false;
            boolean allHandled = true;

            for (Integer minutes : offsets) {
                if (minutes == null) continue;
                LocalDateTime reminder = targetTime.minusMinutes(minutes);
                if (reminder.isAfter(now)) {
                    allHandled = false;
                    skippedCount++;
                    logger.debug("Web Push skip eventId={} offset={}m reason=not due target={} reminder={}",
                            event.getId(), minutes, targetTime, reminder);
                    continue;
                }
                if (reminder.isBefore(now.minusMinutes(45))) {
                    skippedCount++;
                    logger.debug("Web Push skip eventId={} offset={}m reason=outside 45m window reminder={}",
                            event.getId(), minutes, reminder);
                    continue;
                }

                String key = event.getId() + ":" + targetTime + ":" + minutes;
                if (sentOffsets.containsKey(key)) {
                    skippedCount++;
                    logger.debug("Web Push skip eventId={} offset={}m reason=deduplicated",
                            event.getId(), minutes);
                    continue;
                }
                String tickKey = user.getId() + "|" + targetTime + "|" + minutes + "|"
                        + event.getTitle().trim().toLowerCase();
                if (sentInTick.contains(tickKey)) {
                    skippedCount++;
                    logger.debug("Web Push skip eventId={} offset={}m reason=deduplicated in tick",
                            event.getId(), minutes);
                    continue;
                }
                if (sendEventNotification(event, user, targetTime, minutes)) {
                    sentOffsets.put(key, Instant.now());
                    sentInTick.add(tickKey);
                    anySent = true;
                    sentCount++;
                } else {
                    skippedCount++;
                    logger.debug("Web Push skip eventId={} offset={}m reason=no successful push",
                            event.getId(), minutes);
                }
            }

            if (anySent) {
                boolean allOffsetsHandled = offsets.stream().allMatch(minutes -> {
                    if (minutes == null) return true;
                    LocalDateTime reminder = targetTime.minusMinutes(minutes);
                    String key = event.getId() + ":" + targetTime + ":" + minutes;
                    return sentOffsets.containsKey(key) || reminder.isBefore(now.minusMinutes(15));
                });
                if (!allHandled || !allOffsetsHandled) continue;
                event.setNotifiedAt(now);
                eventRepository.save(event);
            }
        }
        logger.info("Web Push scheduled tick end candidates={} skipped={} sent={}",
                candidateCount, skippedCount, sentCount);
    }

    private boolean sendEventNotification(DailyEvent event, User user, LocalDateTime targetTimeUtc, int minutesBefore) {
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
            String body = minutesBefore > 0
                    ? formattedTime + " (" + minutesBefore + "m before)"
                    : formattedTime;
            String payload = objectMapper.writeValueAsString(Map.of(
                    "title", event.getTitle(),
                    "body", body,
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
