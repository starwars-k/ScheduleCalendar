package com.keito.calendar_backend;

import org.springframework.stereotype.Service;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.mail.MailException;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.mail.javamail.MimeMessageHelper;
import org.springframework.transaction.annotation.Transactional;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.keito.calendar_backend.DailyEvent;
import com.keito.calendar_backend.EventRepository;
import com.keito.calendar_backend.User;
import com.keito.calendar_backend.UserRepository;

import jakarta.mail.MessagingException;
import jakarta.mail.internet.MimeMessage;
import javax.crypto.Mac;
import javax.crypto.SecretKeyFactory;
import javax.crypto.spec.PBEKeySpec;
import javax.crypto.spec.SecretKeySpec;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.time.ZonedDateTime;
import java.time.Duration;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.Base64;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;

@Service
public class AuthService {
    private static final Logger logger = LoggerFactory.getLogger(AuthService.class);
    private static final long PASSWORD_RESET_TTL_MS = 1000L * 60 * 15;
    private static final int PASSWORD_RESET_MAX_ATTEMPTS = 3;
    private static final SecureRandom SECURE_RANDOM = new SecureRandom();
    private record PasswordResetEntry(String codeHash, long expiresAtMillis, int failedAttempts) {}
    private final ConcurrentHashMap<String, PasswordResetEntry> passwordResetCodes = new ConcurrentHashMap<>();
    private static final long PASSWORD_RESET_GRANT_TTL_MS = 1000L * 60 * 10;
    private record PasswordResetGrant(String normalizedEmail, long expiresAtMillis) {}
    private final ConcurrentHashMap<String, PasswordResetGrant> passwordResetGrants = new ConcurrentHashMap<>();

    private final UserRepository userRepository;
    private final EventRepository eventRepository;
    private final String secretKey;
    private final String resendApiKey;
    private final String mailFrom;
    private final String mailHost;
    private final ObjectProvider<JavaMailSender> mailSenderProvider;
    private final ObjectMapper objectMapper;
    private final HttpClient httpClient;
    @Autowired(required = false)
    private WebPushService webPushService;
    @Autowired(required = false)
    private UserEventTypeRepository userEventTypeRepository;

    private void notifyPushCacheDirty() {
        if (webPushService != null) webPushService.markDirty();
    }

    @Autowired
    public AuthService(
        UserRepository userRepository,
        EventRepository eventRepository,
        ObjectProvider<JavaMailSender> mailSenderProvider,
        ObjectMapper objectMapper,
        @Value("${app.auth.secret}") String secretKey,
        @Value("${spring.mail.host:}") String mailHost,
        @Value("${app.mail.resend-api-key:}") String resendApiKey,
        @Value("${app.mail.from:}") String mailFrom
    ){
        this(
                userRepository,
                eventRepository,
                mailSenderProvider,
                objectMapper,
                secretKey,
                mailHost,
                resendApiKey,
                mailFrom,
                HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(10)).build());
    }

    AuthService(
        UserRepository userRepository,
        EventRepository eventRepository,
        ObjectProvider<JavaMailSender> mailSenderProvider,
        ObjectMapper objectMapper,
        String secretKey,
        String mailHost,
        String resendApiKey,
        String mailFrom,
        HttpClient httpClient
    ) {
        this.userRepository = userRepository;
        this.eventRepository = eventRepository;
        this.mailSenderProvider = mailSenderProvider;
        this.objectMapper = objectMapper;
        if (secretKey == null || secretKey.trim().length() < 32
                || "change-this-secret-key-in-render-env".equals(secretKey.trim())) {
            throw new IllegalStateException(
                    "APP_AUTH_SECRET must be set to a strong secret of at least 32 characters");
        }
        this.secretKey = secretKey.trim();
        this.mailHost = normalizeOptionalConfig(mailHost);
        this.resendApiKey = normalizeOptionalConfig(resendApiKey);
        this.mailFrom = normalizeOptionalConfig(mailFrom);
        this.httpClient = httpClient;
    }

    private static String normalizeOptionalConfig(String value) {
        return value == null || value.isBlank() ? null : value.trim();
    }

    public String hashPassword(String rawPassword) {
        try {
            byte[] salt = new byte[16];
            new SecureRandom().nextBytes(salt);
            byte[] hash = pbkdf2(rawPassword.toCharArray(), salt);
            return Base64.getEncoder().encodeToString(salt) + ":" + Base64.getEncoder().encodeToString(hash);
        } catch (Exception e) {
            throw new RuntimeException("Error hashing password", e);
        }
    }

    public boolean verifyPassword(String rawPassword, String storedHash) {
        try {
            String[] parts = storedHash.split(":");
            if(parts.length != 2) return false;
            byte[] salt = Base64.getDecoder().decode(parts[0]);
            byte[] expectedHash = Base64.getDecoder().decode(parts[1]);
            byte[] actualHash = pbkdf2(rawPassword.toCharArray(), salt);
            return MessageDigest.isEqual(expectedHash, actualHash);
        } catch (Exception e) {
            return false;
        }
    }

    private byte[] pbkdf2(char[] password, byte[] salt) throws Exception {
        SecretKeyFactory skf = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256");
        PBEKeySpec spec = new PBEKeySpec(password, salt, 65536, 256);
        return skf.generateSecret(spec).getEncoded();
    }

    @Transactional
    public User register(String username, String email, String rawPassword, String language) {
        String cleanUsername = username.trim();
        if (userRepository.existsByUsername(cleanUsername)) {
            throw new IllegalArgumentException("Username is already taken");
        }
        String normalizedEmail = null;
        if (email != null && !email.isBlank()) {
            normalizedEmail = email.trim().toLowerCase();
            if (userRepository.existsByEmail(normalizedEmail)) {
                throw new IllegalArgumentException("Email is already registered");
            }
        }
        User user = new User(cleanUsername, hashPassword(rawPassword));
        user.setEmail(normalizedEmail);
        if ("ja".equals(language)) {
            user.setLanguage("ja");
        }
        User savedUser = userRepository.save(user);
        notifyPushCacheDirty();
        seedDefaultEventsForUser(savedUser);
        return savedUser;
    }

    @Transactional
    public User saveSeasonalEventCountries(User user, String countries) {
        user.setSeasonalEventCountries(countries);
        User saved = userRepository.save(user);
        notifyPushCacheDirty();
        return saved;
    }

    public void seedDefaultEventsForUser(User user) {
        boolean isJapanese = "ja".equalsIgnoreCase(user.getLanguage());
        ZoneId userZone;
        try {
            userZone = ZoneId.of(user.getTimezone());
        } catch (Exception e) {
            userZone = ZoneOffset.UTC;
        }
        LocalDateTime welcomeStart = LocalDateTime.now(userZone).withMinute(0).withSecond(0).withNano(0);
        LocalDateTime welcomeEnd = welcomeStart.plusHours(1);
        DailyEvent defaultEvent = new DailyEvent(
                isJapanese ? "あなただけのManagerにようこそ" : "Welcome to My Manager",
                isJapanese
                        ? "これは最初の予定（イベント）です。編集や削除ができます。"
                        : "This is your first event. You can edit or delete it.",
                ZonedDateTime.of(welcomeStart, userZone).withZoneSameInstant(ZoneOffset.UTC).toLocalDateTime(),
                ZonedDateTime.of(welcomeEnd, userZone).withZoneSameInstant(ZoneOffset.UTC).toLocalDateTime(),
                "Personal",
                true,
                false
        );
        defaultEvent.setUserId(user.getId());
        defaultEvent.setEventTimezone(userZone.getId());
        defaultEvent.setStartTimezone(userZone.getId());
        defaultEvent.setEndTimezone(userZone.getId());
        defaultEvent.setRepeatType("None");

        DailyEvent projectStart = new DailyEvent(
                isJapanese ? "プロジェクト開始" : "Project Start",
                isJapanese
                        ? "Schedule Calendar アプリの開発を開始しました"
                        : "Started developing the Schedule Calendar App",
                LocalDateTime.of(2026, 3, 29, 0, 0, 0),
                LocalDateTime.of(2026, 3, 29, 23, 59, 59),
                "Personal",
                true,
                false
        );
        projectStart.setUserId(user.getId());
        projectStart.setRepeatType("None");

        DailyEvent backendUpload = new DailyEvent(
                "Backend Upload on GitHub and RENDER",
                "Uploaded the backend to GitHub and deployed on RENDER",
                LocalDateTime.of(2026, 8, 20, 0, 0, 0),
                LocalDateTime.of(2026, 8, 20, 23, 59, 59),
                "Personal",
                true,
                false
        );
        backendUpload.setUserId(user.getId());
        backendUpload.setRepeatType("None");

        eventRepository.saveAll(List.of(projectStart, defaultEvent, backendUpload));
        notifyPushCacheDirty();
    }

    public Optional<User> authenticate(String identifier, String rawPassword) {
        String trimmed = identifier.trim();
        Optional<User> userOpt = trimmed.contains("@")
                ? userRepository.findByEmail(trimmed.toLowerCase())
                : userRepository.findByUsername(trimmed);
        if (userOpt.isEmpty() && !trimmed.contains("@")) {
            userOpt = userRepository.findByEmail(trimmed.toLowerCase());
        }
        return userOpt
                .filter(user -> verifyPassword(rawPassword, user.getPasswordHash()));
    }

    public void initiatePasswordReset(String email) {
        initiatePasswordReset(email, "en");
    }

    public void initiatePasswordReset(String email, String acceptLanguage) {
        if (email == null || email.isBlank()) {
            return;
        }
        String normalizedEmail = email.trim().toLowerCase(Locale.ROOT);
        Optional<User> userOpt = userRepository.findByEmail(normalizedEmail);
        if (userOpt.isEmpty()) {
            return;
        }

        User user = userOpt.get();
        if (user.getEmail() == null || user.getEmail().isBlank()) {
            return;
        }
        long now = currentTimeMillis();
        pruneExpiredResetCodes(now);
        pruneExpiredResetGrants(now);
        revokeResetGrantsForEmail(normalizedEmail);
        String resetCode = generateResetCode();
        sendPasswordResetEmail(user.getEmail(), resetCode, acceptLanguage);
        passwordResetCodes.put(normalizedEmail,
                new PasswordResetEntry(hashResetCode(normalizedEmail, resetCode),
                        now + PASSWORD_RESET_TTL_MS, 0));
    }

    @Transactional
    public boolean resetPassword(String resetToken, String newPassword) {
        return resetPassword(null, resetToken, newPassword);
    }

    @Transactional
    public boolean resetPassword(String email, String resetToken, String newPassword) {
        if (newPassword == null || newPassword.length() < 6) {
            return false;
        }
        return verifyResetCode(email, resetToken)
                .map(grant -> resetPasswordWithGrant(grant, newPassword))
                .orElse(false);
    }

    public Optional<String> verifyResetCode(String email, String resetCode) {
        if (email == null || email.isBlank() || resetCode == null || resetCode.isBlank()) {
            return Optional.empty();
        }
        String normalizedEmail = email.trim().toLowerCase(Locale.ROOT);
        String trimmedCode = resetCode.trim();
        long now = currentTimeMillis();
        pruneExpiredResetCodes(now);
        pruneExpiredResetGrants(now);
        String candidateHash = hashResetCode(normalizedEmail, trimmedCode);
        boolean[] matched = new boolean[1];
        passwordResetCodes.compute(normalizedEmail, (ignored, current) -> {
            if (current == null || now > current.expiresAtMillis()) {
                return null;
            }
            if (MessageDigest.isEqual(
                    current.codeHash().getBytes(StandardCharsets.UTF_8),
                    candidateHash.getBytes(StandardCharsets.UTF_8))) {
                matched[0] = true;
                return null;
            }
            int nextFailures = current.failedAttempts() + 1;
            return nextFailures >= PASSWORD_RESET_MAX_ATTEMPTS
                    ? null
                    : new PasswordResetEntry(current.codeHash(),
                            current.expiresAtMillis(), nextFailures);
        });
        if (!matched[0]) {
            return Optional.empty();
        }
        Optional<User> userOpt = userRepository.findByEmail(normalizedEmail);
        if (userOpt.isEmpty()) return Optional.empty();
        String grantToken = generateResetGrantToken();
        revokeResetGrantsForEmail(normalizedEmail);
        passwordResetGrants.put(hashResetGrant(grantToken),
                new PasswordResetGrant(normalizedEmail, now + PASSWORD_RESET_GRANT_TTL_MS));
        return Optional.of(grantToken);
    }

    @Transactional
    public boolean resetPasswordWithGrant(String grantToken, String newPassword) {
        if (grantToken == null || grantToken.isBlank()
                || newPassword == null || newPassword.length() < 6) {
            return false;
        }
        long now = currentTimeMillis();
        pruneExpiredResetGrants(now);
        PasswordResetGrant grant = passwordResetGrants.remove(hashResetGrant(grantToken.trim()));
        if (grant == null || now > grant.expiresAtMillis()) {
            return false;
        }
        Optional<User> userOpt = userRepository.findByEmail(grant.normalizedEmail());
        if (userOpt.isEmpty()) {
            return false;
        }
        User user = userOpt.get();
        user.setPasswordHash(hashPassword(newPassword));
        userRepository.save(user);
        notifyPushCacheDirty();
        return true;
    }

    private void sendPasswordResetEmail(String toEmail, String resetCode, String acceptLanguage) {
        boolean isJapanese = acceptLanguage != null
                && acceptLanguage.toLowerCase().startsWith("ja");
        String subject = isJapanese
                ? "Schedule Calendar - パスワード再設定コード"
                : "Schedule Calendar - Password Reset Code";
        String text = isJapanese
                ? "6桁のパスワード再設定コード（有効期限：15分）:\n\n" + resetCode
                    + "\n\n※3回連続で入力を誤るとコードは無効になります。\nこのメールに心当たりがない場合は破棄してください。"
                : "Your 6-digit password reset code (valid for 15 minutes):\n\n" + resetCode
                    + "\n\nNote: This code becomes invalid after 3 failed attempts.\nIf you did not request this, you can safely ignore this email.";
        sendEmail(toEmail, subject, text);
    }

    String generateResetCode() {
        return String.format(Locale.ROOT, "%06d", SECURE_RANDOM.nextInt(1_000_000));
    }

    long currentTimeMillis() {
        return System.currentTimeMillis();
    }

    private String hashResetCode(String normalizedEmail, String code) {
        return sign("reset-code:" + normalizedEmail + ":" + code);
    }

    private String hashResetGrant(String grantToken) {
        return sign("reset-grant:" + grantToken);
    }

    private String generateResetGrantToken() {
        byte[] bytes = new byte[32];
        SECURE_RANDOM.nextBytes(bytes);
        return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
    }

    private void pruneExpiredResetGrants(long now) {
        passwordResetGrants.entrySet().removeIf(entry ->
                now > entry.getValue().expiresAtMillis());
    }

    private void revokeResetGrantsForEmail(String normalizedEmail) {
        passwordResetGrants.entrySet().removeIf(entry ->
                normalizedEmail.equals(entry.getValue().normalizedEmail()));
    }

    private void pruneExpiredResetCodes(long now) {
        passwordResetCodes.entrySet().removeIf(entry ->
                now > entry.getValue().expiresAtMillis());
    }

    void sendEmail(String to, String subject, String text) {
        if (resendApiKey != null && !resendApiKey.isBlank()) {
            try {
                sendEmailViaResend(to, subject, text);
                return;
            } catch (PasswordResetDeliveryException resendFailure) {
                if (mailHost == null || mailHost.isBlank()) {
                    throw resendFailure;
                }
                logger.warn("Resend email delivery failed; trying configured SMTP fallback");
                try {
                    sendEmailViaSmtp(to, subject, text);
                } catch (PasswordResetDeliveryException smtpFailure) {
                    smtpFailure.addSuppressed(resendFailure);
                    throw smtpFailure;
                }
            }
        } else {
            sendEmailViaSmtp(to, subject, text);
        }
    }

    private void sendEmailViaResend(String to, String subject, String text) {
        String effectiveMailFrom = mailFrom == null || mailFrom.isBlank()
                ? "Schedule Calendar <onboarding@resend.dev>"
                : mailFrom;
        try {
            String jsonBody = objectMapper.writeValueAsString(Map.of(
                    "from", effectiveMailFrom,
                    "to", List.of(to),
                    "subject", subject,
                    "text", text
            ));
            HttpRequest request = HttpRequest.newBuilder()
                    .uri(URI.create("https://api.resend.com/emails"))
                    .timeout(Duration.ofSeconds(20))
                    .header("Authorization", "Bearer " + resendApiKey)
                    .header("Content-Type", "application/json")
                    .header("Accept", "application/json")
                    .POST(HttpRequest.BodyPublishers.ofString(jsonBody))
                    .build();
            HttpResponse<String> response = httpClient.send(
                    request,
                    HttpResponse.BodyHandlers.ofString());
            if (response.statusCode() < 200 || response.statusCode() >= 300) {
                throw new PasswordResetDeliveryException(
                        "Resend rejected the email with HTTP " + response.statusCode()
                                + ": " + response.body());
            }
        } catch (IOException e) {
            throw new PasswordResetDeliveryException("Resend email request failed", e);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new PasswordResetDeliveryException("Resend email request was interrupted", e);
        } catch (IllegalArgumentException e) {
            throw new PasswordResetDeliveryException("Resend email request configuration is invalid", e);
        }
    }

    private void sendEmailViaSmtp(String to, String subject, String text) {
        if (mailHost == null || mailHost.isBlank()) {
            throw new PasswordResetDeliveryException(
                    "MAIL_HOST must be configured when Resend is not enabled");
        }
        String effectiveMailFrom = mailFrom == null || mailFrom.isBlank()
                ? "Schedule Calendar <onboarding@resend.dev>"
                : mailFrom;
        JavaMailSender mailSender = mailSenderProvider.getIfAvailable();
        if (mailSender == null) {
            throw new PasswordResetDeliveryException(
                    "JavaMailSender is unavailable; verify the SMTP configuration");
        }
        try {
            MimeMessage message = mailSender.createMimeMessage();
            MimeMessageHelper helper = new MimeMessageHelper(
                    message,
                    false,
                    StandardCharsets.UTF_8.name());
            helper.setFrom(effectiveMailFrom);
            helper.setTo(to);
            helper.setSubject(subject);
            helper.setText(text, false);
            mailSender.send(message);
        } catch (MessagingException | MailException e) {
            throw new PasswordResetDeliveryException("SMTP email delivery failed", e);
        }
    }

    public static final class PasswordResetDeliveryException extends RuntimeException {
        public PasswordResetDeliveryException(String message) {
            super(message);
        }

        public PasswordResetDeliveryException(String message, Throwable cause) {
            super(message, cause);
        }
    }

    public String generateToken(Long userId) {
        long expiresAt = System.currentTimeMillis() + (1000L * 60 * 60 * 24 * 7); // 7日間有効
        String payload = userId + ":" + expiresAt;
        String signature = sign(payload);
        String rawToken = payload + ":" + signature;
        return Base64.getUrlEncoder().withoutPadding().encodeToString(rawToken.getBytes(StandardCharsets.UTF_8));
    }

    public Optional<Long> parseUserIdFromToken(String token) {
        try {
            if (token == null || token.isBlank()) return Optional.empty();
            String decoded = new String(Base64.getUrlDecoder().decode(token), StandardCharsets.UTF_8);
            String[] parts = decoded.split(":");
            if (parts.length != 3) return Optional.empty();

            Long userId = Long.parseLong(parts[0]);
            long expiresAt = Long.parseLong(parts[1]);
            String signature = parts[2];

            if (System.currentTimeMillis() > expiresAt) {
                return Optional.empty();
            }
            String expectedSignature = sign(parts[0] + ":" + parts[1]);
            if (!MessageDigest.isEqual(signature.getBytes(StandardCharsets.UTF_8), expectedSignature.getBytes(StandardCharsets.UTF_8))) {
                return Optional.empty();
            }
            return Optional.of(userId);
        } catch (Exception e) {
            return Optional.empty();
        }
    }

    private String sign(String data) {
        try {
            Mac mac = Mac.getInstance("HmacSHA256");
            SecretKeySpec secretKeySpec = new SecretKeySpec(secretKey.getBytes(StandardCharsets.UTF_8), "HmacSHA256");
            mac.init(secretKeySpec);
            byte[] rawHmac = mac.doFinal(data.getBytes(StandardCharsets.UTF_8));
            return Base64.getUrlEncoder().withoutPadding().encodeToString(rawHmac);
        } catch (Exception e) {
            throw new RuntimeException("Error signing data", e);
        }
    }

    @Transactional
    public User updateUserSettings(
            Long userId,
            String username,
            String email,
            String birthday,
            String currency,
            String timezone,
            String language,
            Boolean enableTodoList,
            Boolean enablePayroll,
            Boolean enableNotifications,
            Boolean showBirthdayAge,
            Boolean setupComplete,
            String appIconStyle
    ) {
        User user = userRepository.findById(userId)
        .orElseThrow(() -> new IllegalArgumentException("User not found"));

        if (username != null && !username.isBlank()) {
        String cleanUser = username.trim();
        if (cleanUser.length() < 3) {
            throw new IllegalArgumentException("Username must be at least 3 characters");
        }
        Optional<User> existingUser = userRepository.findByUsername(cleanUser);
        if (existingUser.isPresent() && !existingUser.get().getId().equals(userId)) {
            throw new IllegalArgumentException("Username is already taken");
        }
        user.setUsername(cleanUser);
        }
        if (email != null) {
            String trimmedEmail = email.trim().toLowerCase();
            if (trimmedEmail.isEmpty()) {
                user.setEmail(null);
            } else {
                if (!trimmedEmail.matches("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$")) {
                    throw new IllegalArgumentException("Please enter a valid email address");
                }
                Optional<User> existingEmail = userRepository.findByEmail(trimmedEmail);
                if (existingEmail.isPresent() && !existingEmail.get().getId().equals(userId)) {
                    throw new IllegalArgumentException("Email is already registered");
                }
                user.setEmail(trimmedEmail);
            }
        }
        if (birthday != null) {
            user.setBirthday(birthday.trim());
        }
        if (currency != null && !currency.isBlank()) {
            String normalizedCurrency = currency.trim().toUpperCase();
            if (!normalizedCurrency.equals("USD") && !normalizedCurrency.equals("JPY")) {
                throw new IllegalArgumentException("Unsupported currency: " + currency);
            }
            String previousCurrency = user.getCurrency() == null ? "USD" : user.getCurrency();
            if (!previousCurrency.equals(normalizedCurrency)) {
                if (Double.compare(user.getTaxRatePercent(), defaultTaxRate(previousCurrency)) == 0) {
                    user.setTaxRatePercent(defaultTaxRate(normalizedCurrency));
                }
                if (Double.compare(user.getPayrollTargetAmount(), defaultPayrollTarget(previousCurrency)) == 0) {
                    user.setPayrollTargetAmount(defaultPayrollTarget(normalizedCurrency));
                }
            }
            user.setCurrency(normalizedCurrency);
        }
        if (timezone != null && !timezone.isBlank()) {
            user.setTimezone(timezone.trim());
        }
        if (language != null && !language.isBlank()) {
            String normalizedLang = language.trim().toLowerCase();
            if (!normalizedLang.equals("en") && !normalizedLang.equals("ja")) {
                throw new IllegalArgumentException("Unsupported language: " + language);
            }
            user.setLanguage(normalizedLang);
        }
        if (enableTodoList != null) {
            user.setEnableTodoList(enableTodoList);
        }
        if (enablePayroll != null) {
            user.setEnablePayroll(enablePayroll);
        }
        if (enableNotifications != null) {
            user.setEnableNotifications(enableNotifications);
        }
        if (showBirthdayAge != null) {
            user.setShowBirthdayAge(showBirthdayAge);
        }
        if (appIconStyle != null) {
            String normalizedStyle = appIconStyle.trim();
            if (!Set.of("classic", "white", "black", "slate", "sand", "green")
                    .contains(normalizedStyle)) {
                throw new IllegalArgumentException("Unsupported appIconStyle: " + appIconStyle);
            }
            user.setAppIconStyle(normalizedStyle);
        }
        if (setupComplete != null) {
            user.setSetupComplete(setupComplete);
        }
        User savedUser = userRepository.save(user);
        notifyPushCacheDirty();
        if (timezone != null && !timezone.isBlank()) {
            syncWelcomeEventTimezone(savedUser);
        }
        if (birthday != null || timezone != null || language != null || username != null || showBirthdayAge != null) {
            ensureBirthdayEventForUser(savedUser);
        }
        return savedUser;
    }

    private double defaultTaxRate(String currency) {
        return "JPY".equals(currency) ? 10.21 : 0.0;
    }

    private double defaultPayrollTarget(String currency) {
        return "JPY".equals(currency) ? 50000.0 : 1000.0;
    }

    @Transactional
    public void syncWelcomeEventTimezone(User user) {
        if (user == null || user.getId() == null) return;
        ZoneId userZone;
        try {
            userZone = ZoneId.of(user.getTimezone());
        } catch (Exception e) {
            userZone = ZoneOffset.UTC;
        }

        List<DailyEvent> welcomeEvents = eventRepository.findByUserId(user.getId()).stream()
                .filter(event -> "Welcome to My Manager".equals(event.getTitle())
                        || "Welcome to Your Calendar!".equals(event.getTitle())
                        || "あなただけのManagerにようこそ".equals(event.getTitle()))
                .toList();
        boolean needsUpdate = false;
        for (DailyEvent event : welcomeEvents) {
            if (userZone.getId().equals(event.getEventTimezone())
                    && userZone.getId().equals(event.getStartTimezone())
                    && userZone.getId().equals(event.getEndTimezone())) {
                continue;
            }
            event.setEventTimezone(userZone.getId());
            event.setStartTimezone(userZone.getId());
            event.setEndTimezone(userZone.getId());
            needsUpdate = true;
        }
        if (needsUpdate) {
            eventRepository.saveAll(welcomeEvents);
            notifyPushCacheDirty();
        }
    }

    @Transactional
    public void ensureBirthdayEventForUser(User user) {
        if (user == null || user.getId() == null) return;

        String birthdaySeriesId = "BIRTHDAY_" + user.getId();
        List<DailyEvent> existingSeries = eventRepository.findBySeriesIdAndUserId(birthdaySeriesId, user.getId());

        String birthdayStr = user.getBirthday();
        if (birthdayStr == null || birthdayStr.isBlank()) {
            if (!existingSeries.isEmpty()) {
                eventRepository.deleteAll(existingSeries);
                notifyPushCacheDirty();
            }
            return;
        }

        LocalDate birthDate;
        try {
            birthDate = LocalDate.parse(birthdayStr.trim());
        } catch (Exception e) {
            return;
        }

        ZoneId userZone;
        try {
            String tz = user.getTimezone();
            userZone = (tz != null && !tz.isBlank()) ? ZoneId.of(tz.trim()) : ZoneOffset.UTC;
        } catch (Exception e) {
            userZone = ZoneOffset.UTC;
        }

        String targetZoneId = userZone.getId();
        boolean isJa = "ja".equalsIgnoreCase(user.getLanguage());
        String expectedDesc = isJa ? "自動登録された誕生日イベント" : "Automatically created birthday event";

        // Clean up any legacy auto-created birthday events that did not use birthdaySeriesId
        eventRepository.deleteByUserIdAndSeriesIdIsNullAndDescriptionIn(
            user.getId(), 
            List.of("Automatically created birthday event", "自動登録された誕生日イベント")
        );
        notifyPushCacheDirty();

        int birthYear = birthDate.getYear();
        int currentYear = LocalDate.now(userZone).getYear();
        int startYear = birthYear;
        int horizonYear = currentYear + 9;

        // Index existing occurrences by year so we update them in-place and backfill from birthYear
        java.util.Map<Integer, DailyEvent> existingByYear = new java.util.HashMap<>();
        List<DailyEvent> duplicatesToDelete = new java.util.ArrayList<>();
        for (DailyEvent ev : existingSeries) {
            ZoneId evZone;
            try {
                evZone = (ev.getStartTimezone() != null && !ev.getStartTimezone().isBlank())
                        ? ZoneId.of(ev.getStartTimezone())
                        : userZone;
            } catch (Exception e) {
                evZone = userZone;
            }
            int evYear = (ev.getStartTime() != null)
                    ? ZonedDateTime.of(ev.getStartTime(), ZoneOffset.UTC).withZoneSameInstant(evZone).getYear()
                    : currentYear;
            if (existingByYear.containsKey(evYear)) {
                duplicatesToDelete.add(ev);
            } else {
                existingByYear.put(evYear, ev);
            }
        }
        if (!duplicatesToDelete.isEmpty()) {
            eventRepository.deleteAll(duplicatesToDelete);
            notifyPushCacheDirty();
        }

        List<DailyEvent> toSave = new java.util.ArrayList<>();
        for (int year = startYear; year <= horizonYear; year++) {
            LocalDate occurrenceDate = birthDate.withYear(year);
            LocalDateTime expectedStartUtc = ZonedDateTime.of(occurrenceDate.atStartOfDay(), userZone)
                    .withZoneSameInstant(ZoneOffset.UTC)
                    .toLocalDateTime();
            LocalDateTime expectedEndUtc = ZonedDateTime.of(occurrenceDate.atTime(23, 59, 59), userZone)
                    .withZoneSameInstant(ZoneOffset.UTC)
                    .toLocalDateTime();
            String expectedTitle = buildBirthdayTitle(user, birthDate, year);

            DailyEvent existing = existingByYear.get(year);
            if (existing != null) {
                boolean needsUpdate = !expectedTitle.equals(existing.getTitle())
                        || !expectedDesc.equals(existing.getDescription())
                        || !"Birthday".equals(existing.getEventType())
                        || !existing.getIsAllDay()
                        || !existing.getIsRepeating()
                        || !"Yearly".equals(existing.getRepeatType())
                        || existing.getEndOn()
                        || !birthdaySeriesId.equals(existing.getSeriesId())
                        || !targetZoneId.equals(existing.getEventTimezone())
                        || !targetZoneId.equals(existing.getStartTimezone())
                        || !targetZoneId.equals(existing.getEndTimezone())
                        || !expectedStartUtc.equals(existing.getStartTime())
                        || !expectedEndUtc.equals(existing.getEndTime());

                if (needsUpdate) {
                    existing.setTitle(expectedTitle);
                    existing.setDescription(expectedDesc);
                    existing.setEventType("Birthday");
                    existing.setIsAllDay(true);
                    existing.setIsRepeating(true);
                    existing.setRepeatType("Yearly");
                    existing.setEndOn(false);
                    existing.setSeriesId(birthdaySeriesId);
                    existing.setEventTimezone(targetZoneId);
                    existing.setStartTimezone(targetZoneId);
                    existing.setEndTimezone(targetZoneId);
                    existing.setStartTime(expectedStartUtc);
                    existing.setEndTime(expectedEndUtc);
                    toSave.add(existing);
                }
            } else {
                DailyEvent occurrence = new DailyEvent(
                        expectedTitle,
                        expectedDesc,
                        expectedStartUtc,
                        expectedEndUtc,
                        "Birthday",
                        true,
                        true
                );
                occurrence.setUserId(user.getId());
                occurrence.setEventTimezone(targetZoneId);
                occurrence.setStartTimezone(targetZoneId);
                occurrence.setEndTimezone(targetZoneId);
                occurrence.setRepeatType("Yearly");
                occurrence.setEndOn(false);
                occurrence.setSeriesId(birthdaySeriesId);
                occurrence.setIsNotificationEnabled(false);
                occurrence.setNotificationMinutesBefore(15);
                toSave.add(occurrence);
            }
        }

        if (!toSave.isEmpty()) {
            eventRepository.saveAll(toSave);
            notifyPushCacheDirty();
        }
    }

    public String buildBirthdayTitle(User user, LocalDate birthDate, int targetYear) {
        int age = targetYear - birthDate.getYear();
        boolean isJa = "ja".equalsIgnoreCase(user.getLanguage());
        if (!user.isShowBirthdayAge()) {
            return isJa
                    ? user.getUsername() + "の誕生日"
                    : user.getUsername() + "'s Birthday";
        }
        if (isJa) {
            return age > 0
                    ? user.getUsername() + "の" + age + "歳の誕生日"
                    : user.getUsername() + "の誕生日";
        }
        return age > 0
                ? user.getUsername() + "'s " + formatOrdinal(age) + " Birthday"
                : user.getUsername() + "'s Birthday";
    }

    private String formatOrdinal(int number) {
        int mod100 = number % 100;
        if (mod100 >= 11 && mod100 <= 13) {
            return number + "th";
        }
        return switch (number % 10) {
            case 1 -> number + "st";
            case 2 -> number + "nd";
            case 3 -> number + "rd";
            default -> number + "th";
        };
    }

    @Transactional
    public boolean changePassword(Long userId, String currentPassword, String newPassword) {
        Optional<User> userOpt = userRepository.findById(userId);
        if (userOpt.isEmpty()) return false;
        User user = userOpt.get();
        if (!verifyPassword(currentPassword, user.getPasswordHash())) {
            return false;
        }
        user.setPasswordHash(hashPassword(newPassword));
        userRepository.save(user);
        return true;
    }

    @Transactional
    public boolean deleteAccount(Long userId, String password) {
        Optional<User> userOpt = userRepository.findById(userId);
        if (userOpt.isEmpty()) return false;
        User user = userOpt.get();
        if (!verifyPassword(password, user.getPasswordHash())) {
            return false;
        }
        eventRepository.deleteByUserId(userId);
        if (userEventTypeRepository != null) userEventTypeRepository.deleteByUserId(userId);
        userRepository.delete(user);
        notifyPushCacheDirty();
        return true;
    }
}
