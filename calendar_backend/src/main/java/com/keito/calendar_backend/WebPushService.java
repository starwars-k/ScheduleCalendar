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
import java.util.concurrent.atomic.AtomicLong;
import java.time.Duration;
import java.util.Collections;
import nl.martijndwars.webpush.Notification;
import nl.martijndwars.webpush.PushService;
import org.apache.http.HttpResponse;
import org.bouncycastle.jce.provider.BouncyCastleProvider;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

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
    private final AtomicLong dirtyGeneration = new AtomicLong(1);
    private volatile long loadedGeneration;
    private volatile Instant nextFullRefreshAt;
    private volatile Instant nextRetryAt;
    private volatile boolean hasSubscriptions;
    private volatile NotificationCache notificationCache = NotificationCache.empty();

    public record CachedEvent(
            Long id,
            Long userId,
            String title,
            LocalDateTime targetTimeUtc,
            List<Integer> allOffsets,
            List<Integer> windowOffsets,
            boolean isComplete
    ) {}

    public record CachedUser(Long id, boolean enableNotifications, String timezone) {}

    private record NotificationCache(List<CachedEvent> events, Map<Long, CachedUser> users) {
        private static NotificationCache empty() {
            return new NotificationCache(List.of(), Map.of());
        }
    }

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
        markDirty();
    }

    public void markDirty() {
        if (TransactionSynchronizationManager.isActualTransactionActive()) {
            TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
                @Override
                public void afterCommit() {
                    dirtyGeneration.incrementAndGet();
                }
            });
        } else {
            dirtyGeneration.incrementAndGet();
        }
    }

    @Scheduled(fixedRate = 300000)
    public void sendDueNotifications() {
        if (publicKey.isBlank() || privateKey.isBlank()) {
            logger.warn("Web Push skipped: VAPID keys are not configured");
            return;
        }
        Instant nowInstant = Instant.now();
        LocalDateTime now = LocalDateTime.ofInstant(nowInstant, ZoneOffset.UTC);
        Instant cutoff = nowInstant.minus(Duration.ofHours(24));
        sentOffsets.entrySet().removeIf(entry -> entry.getValue().isBefore(cutoff));

        boolean reloadOccurred = loadedGeneration < dirtyGeneration.get()
                || nextFullRefreshAt == null
                || !nowInstant.isBefore(nextFullRefreshAt);
        if (reloadOccurred && (nextRetryAt == null || !nowInstant.isBefore(nextRetryAt))) {
            reloadOccurred = reloadFromDatabase(nowInstant, now);
        } else {
            reloadOccurred = false;
        }
        if (!hasSubscriptions || notificationCache.events().isEmpty()) return;

        Set<String> sentInTick = new HashSet<>();
        int skippedCount = 0;
        int sentCount = 0;
        int candidateCount = notificationCache.events().size();
        List<CachedEvent> remainingEvents = new ArrayList<>(notificationCache.events());
        for (CachedEvent event : notificationCache.events()) {
            if (event.isComplete()) {
                skippedCount++;
                continue;
            }
            CachedUser user = notificationCache.users().get(event.userId());
            if (user == null || !user.enableNotifications()) {
                skippedCount++;
                continue;
            }
            LocalDateTime targetTime = event.targetTimeUtc();
            List<Integer> offsets = event.allOffsets();
            boolean anySent = false;
            boolean allHandled = true;

            for (Integer minutes : offsets) {
                if (minutes == null) continue;
                LocalDateTime reminder = targetTime.minusMinutes(minutes);
                if (reminder.isAfter(now)) {
                    allHandled = false;
                    skippedCount++;
                    logger.debug("Web Push skip eventId={} offset={}m reason=not due target={} reminder={}",
                            event.id(), minutes, targetTime, reminder);
                    continue;
                }
                if (reminder.isBefore(now.minusMinutes(45))) {
                    skippedCount++;
                    logger.debug("Web Push skip eventId={} offset={}m reason=outside 45m window reminder={}",
                            event.id(), minutes, reminder);
                    continue;
                }

                String key = event.id() + ":" + targetTime + ":" + minutes;
                if (sentOffsets.containsKey(key)) {
                    skippedCount++;
                    logger.debug("Web Push skip eventId={} offset={}m reason=deduplicated",
                            event.id(), minutes);
                    continue;
                }
                String tickKey = user.id() + "|" + targetTime + "|" + minutes + "|"
                        + event.title().trim().toLowerCase();
                if (sentInTick.contains(tickKey)) {
                    skippedCount++;
                    logger.debug("Web Push skip eventId={} offset={}m reason=deduplicated in tick",
                            event.id(), minutes);
                    continue;
                }
                if (sendCachedEventNotification(event, user, targetTime, minutes)) {
                    sentOffsets.put(key, Instant.now());
                    sentInTick.add(tickKey);
                    anySent = true;
                    sentCount++;
                } else {
                    skippedCount++;
                    logger.debug("Web Push skip eventId={} offset={}m reason=no successful push",
                            event.id(), minutes);
                }
            }

            if (anySent) {
                boolean allOffsetsHandled = offsets.stream().allMatch(minutes -> {
                    if (minutes == null) return true;
                    LocalDateTime reminder = targetTime.minusMinutes(minutes);
                    String key = event.id() + ":" + targetTime + ":" + minutes;
                    return sentOffsets.containsKey(key) || reminder.isBefore(now.minusMinutes(45));
                });
                if (allHandled && allOffsetsHandled) {
                    eventRepository.findById(event.id()).ifPresent(entity -> {
                        entity.setNotifiedAt(now);
                        eventRepository.save(entity);
                    });
                    remainingEvents.removeIf(cached -> cached.id().equals(event.id()));
                }
            }
        }
        if (!remainingEvents.equals(notificationCache.events())) {
            notificationCache = new NotificationCache(List.copyOf(remainingEvents), Map.copyOf(notificationCache.users()));
        }
        if (reloadOccurred || sentCount > 0) {
            logger.info("Web Push scheduled tick end reload={} candidates={} skipped={} sent={}",
                    reloadOccurred, candidateCount, skippedCount, sentCount);
        }
    }

    private LocalDateTime targetTimeFor(DailyEvent event) {
        return Boolean.TRUE.equals(event.getIsTodo()) ? event.getEndTime() : event.getStartTime();
    }

    private boolean reloadFromDatabase(Instant reloadTime, LocalDateTime loadNow) {
        long targetGeneration = dirtyGeneration.get();
        try {
            if (subscriptionRepository.count() == 0) {
                notificationCache = NotificationCache.empty();
                hasSubscriptions = false;
                loadedGeneration = targetGeneration;
                nextFullRefreshAt = reloadTime.plus(Duration.ofHours(12));
                nextRetryAt = null;
                logger.info("Web Push cache reload complete utc={} candidates=0 users=0 subscriptions=0",
                        loadNow);
                return true;
            }

            List<DailyEvent> candidates = eventRepository.findNotificationCandidatesInWindow(
                    loadNow.minusDays(31), loadNow.plusDays(31));
            Set<Long> userIds = new HashSet<>();
            for (DailyEvent event : candidates) {
                if (!event.getIsComplete() && event.getUserId() != null
                        && targetTimeFor(event) != null) {
                    userIds.add(event.getUserId());
                }
            }

            Map<Long, CachedUser> usersById = new HashMap<>();
            if (!userIds.isEmpty()) {
                for (User user : userRepository.findAllById(userIds)) {
                    usersById.put(user.getId(),
                            new CachedUser(user.getId(), user.isEnableNotifications(), user.getTimezone()));
                }
            }

            LocalDateTime reminderWindowStart = loadNow.minusMinutes(45);
            LocalDateTime reminderWindowEnd = loadNow.plusHours(48);
            List<CachedEvent> cachedEvents = new ArrayList<>();
            for (DailyEvent event : candidates) {
                if (Boolean.TRUE.equals(event.getIsComplete()) || event.getUserId() == null
                        || targetTimeFor(event) == null) continue;
                CachedUser user = usersById.get(event.getUserId());
                if (user == null || !user.enableNotifications()) continue;

                List<Integer> notificationTimes = event.getNotificationTimes();
                if (notificationTimes == null || notificationTimes.isEmpty()) {
                    notificationTimes = List.of(event.getNotificationMinutesBefore());
                }
                List<Integer> allOffsets = Collections.unmodifiableList(
                        new ArrayList<>(new TreeSet<>(notificationTimes)));
                List<Integer> windowOffsets = Collections.unmodifiableList(
                        allOffsets.stream()
                                .filter(minutes -> minutes != null)
                                .filter(minutes -> {
                                            LocalDateTime reminder = targetTimeFor(event).minusMinutes(minutes);
                                    return !reminder.isBefore(reminderWindowStart)
                                            && !reminder.isAfter(reminderWindowEnd);
                                })
                                .toList());
                if (windowOffsets.isEmpty()) continue;

                cachedEvents.add(new CachedEvent(
                        event.getId(),
                        event.getUserId(),
                        event.getTitle(),
                        targetTimeFor(event),
                        allOffsets,
                        windowOffsets,
                        Boolean.TRUE.equals(event.getIsComplete())));
            }

            notificationCache = new NotificationCache(
                    Collections.unmodifiableList(cachedEvents),
                    Collections.unmodifiableMap(usersById));
            hasSubscriptions = true;
            loadedGeneration = targetGeneration;
            nextFullRefreshAt = reloadTime.plus(Duration.ofHours(12));
            nextRetryAt = null;
            logger.info("Web Push cache reload complete utc={} candidates={} users={}",
                    loadNow, cachedEvents.size(), usersById.size());
            return true;
        } catch (Exception exception) {
            nextRetryAt = reloadTime.plus(Duration.ofMinutes(15));
            logger.warn("Web Push cache reload failed; retry deferred until {}", nextRetryAt, exception);
            return false;
        }
    }

    private boolean sendCachedEventNotification(CachedEvent event, CachedUser user,
                                                 LocalDateTime targetTimeUtc, int minutesBefore) {
        List<PushSubscription> subscriptions = subscriptionRepository.findByUserId(event.userId());
        if (subscriptions.isEmpty()) return false;
        try {
            PushService pushService = new PushService(publicKey, privateKey, subject);
            ZoneId timezone;
            try {
                timezone = user.timezone() == null
                        ? ZoneOffset.UTC
                        : ZoneId.of(user.timezone());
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
                    "title", event.title(),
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
                        markDirty();
                    }
                } catch (Exception exception) {
                    logger.warn("Failed to send push notification to endpoint {}", subscription.getEndpoint(), exception);
                }
            }
            return sent;
        } catch (Exception exception) {
            logger.warn("Failed to prepare push notification for event {}", event.id(), exception);
            return false;
        }
    }
}
