package com.keito.calendar_backend;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.*;
import java.util.*;

@RestController
@RequestMapping("/api/events")
public class EventController {

    private final EventRepository eventRepository;
    private final UserRepository userRepository;
    private final HttpClient httpClient = HttpClient.newBuilder()
            .connectTimeout(java.time.Duration.ofSeconds(5))
            .build();
    private final ObjectMapper objectMapper = new ObjectMapper();
    private record HolidayEntry(LocalDate date, String localName, String englishName) {}
    private record CachedHolidays(Instant fetchedAt, List<HolidayEntry> entries) {}
    private final Map<String, CachedHolidays> holidayCache = new java.util.concurrent.ConcurrentHashMap<>();
    private final Set<Long> birthdayEnsuredUsers = java.util.concurrent.ConcurrentHashMap.newKeySet();
    private static final List<DayOfWeek> CUSTOM_REPEAT_DAY_ORDER = List.of(
            DayOfWeek.SUNDAY,
            DayOfWeek.MONDAY,
            DayOfWeek.TUESDAY,
            DayOfWeek.WEDNESDAY,
            DayOfWeek.THURSDAY,
            DayOfWeek.FRIDAY,
            DayOfWeek.SATURDAY);
    private static final Map<String, DayOfWeek> CUSTOM_REPEAT_DAY_BY_TOKEN = Map.of(
            "SUN", DayOfWeek.SUNDAY,
            "MON", DayOfWeek.MONDAY,
            "TUE", DayOfWeek.TUESDAY,
            "WED", DayOfWeek.WEDNESDAY,
            "THU", DayOfWeek.THURSDAY,
            "FRI", DayOfWeek.FRIDAY,
            "SAT", DayOfWeek.SATURDAY);

    private final AuthService authService;
    private final TodoRepository todoRepository;
    private final JobRepository jobRepository;
    private final SecurityAlertService securityAlertService;
    private WebPushService webPushService;

    public EventController(
            EventRepository eventRepository,
            UserRepository userRepository,
            AuthService authService,
            TodoRepository todoRepository,
            JobRepository jobRepository
    ) {
        this(eventRepository, userRepository, authService, todoRepository, jobRepository, null);
    }

    @org.springframework.beans.factory.annotation.Autowired
    public EventController(
            EventRepository eventRepository,
            UserRepository userRepository,
            AuthService authService,
            TodoRepository todoRepository,
            JobRepository jobRepository,
            @org.springframework.beans.factory.annotation.Autowired(required = false)
            SecurityAlertService securityAlertService
    ) {
        this.eventRepository = eventRepository;
        this.userRepository = userRepository;
        this.authService = authService;
        this.todoRepository = todoRepository;
        this.jobRepository = jobRepository;
        this.securityAlertService = securityAlertService;
    }

    @org.springframework.beans.factory.annotation.Autowired(required = false)
    public void setWebPushService(WebPushService webPushService) {
        this.webPushService = webPushService;
    }

    private Optional<User> getAuthenticatedUser(String authHeader) {
        if (authHeader == null || !authHeader.startsWith("Bearer ")) {
            return Optional.empty();
        }
        String token = authHeader.substring(7);
        return authService.parseUserIdFromToken(token)
                .flatMap(userRepository::findById);
    }

    private ZoneId resolveZoneId(String zoneStr, ZoneId fallback) {
        if (zoneStr == null || zoneStr.isBlank()) {
            return fallback;
        }
        try {
            return ZoneId.of(zoneStr.trim());
        } catch (Exception e) {
            return fallback;
        }
    }

    private LocalDateTime toUtc(LocalDateTime localDateTime, ZoneId sourceZone) {
        if (localDateTime == null) return null;
        return ZonedDateTime.of(localDateTime, sourceZone)
                .withZoneSameInstant(ZoneOffset.UTC)
                .toLocalDateTime();
    }

    private LocalDateTime fromUtc(LocalDateTime utcDateTime, ZoneId targetZone) {
        if (utcDateTime == null) return null;
        return ZonedDateTime.of(utcDateTime, ZoneOffset.UTC)
                .withZoneSameInstant(targetZone)
                .toLocalDateTime();
    }

    // 1. イベント一覧取得（DBのUTC時刻をユーザーのタイムゾーンに変換して返却）
    @GetMapping({"", "/"})
    public ResponseEntity<?> getAllEvents(
            @RequestHeader(value = "Authorization", required = false) String authHeader,
            @RequestParam(value = "targetYear", required = false) Integer targetYear
    ) {
        Optional<User> userOpt = getAuthenticatedUser(authHeader);
        if (userOpt.isEmpty()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }

        Long userId = userOpt.get().getId();
        if (birthdayEnsuredUsers.add(userId)) {
            authService.ensureBirthdayEventForUser(userOpt.get());
        }
        List<DailyEvent> events = eventRepository.findByUserId(userId);
        ensureYearlyEventsUpTo(userOpt.get(), events, targetYear);
        ensureHolidaysForUser(userOpt.get(), events, targetYear);
        for (DailyEvent event : events) {
            String fallbackTz = event.getEventTimezone() != null ? event.getEventTimezone() : "UTC";
            if (event.getStartTimezone() == null || event.getStartTimezone().isBlank()) {
                event.setStartTimezone(fallbackTz);
            }
            if (event.getEndTimezone() == null || event.getEndTimezone().isBlank()) {
                event.setEndTimezone(fallbackTz);
            }
        }
        return ResponseEntity.ok(events);
    }

    private void ensureYearlyEventsUpTo(User user, List<DailyEvent> events, Integer targetYear) {
        Long userId = user.getId();
        Map<String, List<DailyEvent>> yearlySeriesMap = new HashMap<>();
        for (DailyEvent event : events) {
            if (event.getIsRepeating()
                    && "Yearly".equals(event.getRepeatType())
                    && event.getSeriesId() != null
                    && !event.getSeriesId().isBlank()
                    && event.getStartTime() != null
                    && event.getEndTime() != null) {
                yearlySeriesMap.computeIfAbsent(event.getSeriesId(), k -> new ArrayList<>()).add(event);
            }
        }

        LocalDate userBirthDate = null;
        if (user.getBirthday() != null && !user.getBirthday().isBlank()){
            try {
                userBirthDate = LocalDate.parse(user.getBirthday().trim());
            } catch (Exception ignored) {}
        }

        List<DailyEvent> newlyGenerated = new ArrayList<>();
        for (Map.Entry<String, List<DailyEvent>> entry : yearlySeriesMap.entrySet()) {
            DailyEvent latest = entry.getValue().stream()
                    .max(Comparator.comparing(DailyEvent::getStartTime))
                    .orElse(null);
            if (latest == null) continue;

            ZoneId baseZone = resolveZoneId(latest.getEventTimezone(), ZoneOffset.UTC);
            ZoneId startZone = resolveZoneId(latest.getStartTimezone(), baseZone);
            ZoneId endZone = resolveZoneId(latest.getEndTimezone(), startZone);

            ZonedDateTime latestStart = ZonedDateTime.of(fromUtc(latest.getStartTime(), startZone), startZone);
            ZonedDateTime latestEnd = ZonedDateTime.of(fromUtc(latest.getEndTime(), endZone), endZone);
            ZonedDateTime repeatEndLimit = (latest.getEndOn() && latest.getRepeatEndOn() != null)
                    ? ZonedDateTime.of(fromUtc(latest.getRepeatEndOn(), startZone), startZone)
                    : null;

            int requestedYear = (targetYear != null) ? targetYear : LocalDate.now(startZone).getYear();
            int horizonYear = requestedYear + 9;
            if (latestStart.getYear() >= horizonYear) continue;

            boolean isBirthdaySeries = "Birthday".equalsIgnoreCase(latest.getEventType()) || entry.getKey().startsWith("BIRTHDAY_");

            int step = 1;
            while (step <= 200) {
                ZonedDateTime nextStart = latestStart.plusYears(step);
                ZonedDateTime nextEnd = latestEnd.plusYears(step);
                if (nextStart.getYear() > horizonYear) break;
                if (repeatEndLimit != null && nextStart.isAfter(repeatEndLimit)) break;

                String occurrenceTitle = (isBirthdaySeries && userBirthDate != null)
                    ? authService.buildBirthdayTitle(user, userBirthDate, nextStart.getYear())
                    : latest.getTitle();

                DailyEvent occurrence = new DailyEvent(
                        occurrenceTitle,
                        latest.getDescription(),
                        nextStart.withZoneSameInstant(ZoneOffset.UTC).toLocalDateTime(),
                        nextEnd.withZoneSameInstant(ZoneOffset.UTC).toLocalDateTime(),
                        latest.getEventType(),
                        latest.getIsAllDay(),
                        true
                );
                occurrence.setUserId(userId);
                occurrence.setEventTimezone(startZone.getId());
                occurrence.setStartTimezone(startZone.getId());
                occurrence.setEndTimezone(endZone.getId());
                occurrence.setRepeatType("Yearly");
                occurrence.setRepeatDays(latest.getRepeatDays());
                copyCustomRepeatFields(latest, occurrence);
                occurrence.setEndOn(latest.getEndOn());
                occurrence.setRepeatEndOn(latest.getRepeatEndOn());
                occurrence.setSeriesId(entry.getKey());
                occurrence.setJobId(latest.getJobId());
                occurrence.setIsPaidJob(latest.getIsPaidJob());
                copyShiftPayrollFields(latest, occurrence);
                occurrence.setIsNotificationEnabled(latest.getIsNotificationEnabled());
                occurrence.setNotificationMinutesBefore(latest.getNotificationMinutesBefore());
                occurrence.setNotificationTimes(latest.getNotificationTimes());
                newlyGenerated.add(occurrence);
                step++;
            }
        }

        if (!newlyGenerated.isEmpty()) {
            events.addAll(eventRepository.saveAll(newlyGenerated));
        }
    }

    private String resolveCountryCodeFromTimezone(String timezone) {
        if (timezone == null || timezone.isBlank()) return "US";
        String tz = timezone.trim();
        if (tz.equals("Asia/Tokyo") || tz.startsWith("Japan")) return "JP";
        if (tz.startsWith("America/")) return "US";
        if (tz.equals("Europe/London")) return "GB";
        if (tz.equals("Asia/Seoul")) return "KR";
        if (tz.startsWith("Australia/")) return "AU";
        return null;
    }

    private List<HolidayEntry> getPublicHolidays(int year, String countryCode) {
        String cacheKey = countryCode + "_" + year;
        CachedHolidays cached = holidayCache.get(cacheKey);
        if (cached != null && cached.fetchedAt().isAfter(Instant.now().minus(java.time.Duration.ofHours(24)))) {
            return cached.entries();
        }
        try {
            HttpRequest request = HttpRequest.newBuilder()
                    .uri(URI.create("https://date.nager.at/api/v3/PublicHolidays/" + year + "/" + countryCode))
                    .timeout(java.time.Duration.ofSeconds(6))
                    .header("Accept", "application/json")
                    .GET()
                    .build();
            HttpResponse<String> response = httpClient.send(request, HttpResponse.BodyHandlers.ofString());
            if (response.statusCode() == 200 && response.body() != null) {
                JsonNode root = objectMapper.readTree(response.body());
                List<HolidayEntry> parsed = new ArrayList<>();
                if (root.isArray()) {
                    for (JsonNode node : root) {
                        String dateStr = node.path("date").asText("");
                        String localName = node.path("localName").asText("");
                        String englishName = node.path("name").asText(localName);
                        if (!dateStr.isEmpty() && !englishName.isEmpty()) {
                            parsed.add(new HolidayEntry(
                                    LocalDate.parse(dateStr),
                                    localName.isEmpty() ? englishName : localName,
                                    englishName
                            ));
                        }
                    }
                }
                if (!parsed.isEmpty()) {
                    holidayCache.put(cacheKey, new CachedHolidays(Instant.now(), parsed));
                    return parsed;
                }
            }
        } catch (Exception ignored) {
            // Keep cached list if external holiday API is temporarily unreachable
        }
        return cached != null ? cached.entries() : List.of();
    }

    private void ensureHolidaysForUser(User user, List<DailyEvent> events, Integer targetYear) {
        String countryCode = resolveCountryCodeFromTimezone(user.getTimezone());
        if (countryCode == null) return;

        ZoneId userZone = resolveZoneId(user.getTimezone(), ZoneOffset.UTC);
        int baseYear = (targetYear != null) ? targetYear : LocalDate.now(userZone).getYear();
        boolean isJapanese = "ja".equalsIgnoreCase(user.getLanguage());

        Set<String> existingHolidayKeys = new HashSet<>();
        for (DailyEvent ev : events) {
            if (ev.getSeriesId() != null && ev.getSeriesId().startsWith("HOLIDAY_")) {
                existingHolidayKeys.add(ev.getSeriesId());
            }
        }

        List<DailyEvent> toInsert = new ArrayList<>();
        for (int year : List.of(baseYear, baseYear + 1)) {
            for (HolidayEntry h : getPublicHolidays(year, countryCode)) {
                String holidayKey = "HOLIDAY_" + countryCode + "_" + h.date() + "_" + h.englishName();
                if (existingHolidayKeys.contains(holidayKey)) continue;

                LocalDateTime startLocal = h.date().atStartOfDay();
                LocalDateTime endLocal = h.date().atTime(23, 59, 59);

                DailyEvent holidayEvent = new DailyEvent();
                holidayEvent.setUserId(user.getId());
                holidayEvent.setTitle(isJapanese ? h.localName() : h.englishName());
                holidayEvent.setEventType("Holiday");
                holidayEvent.setDescription("Public Holiday (" + countryCode + ")");
                holidayEvent.setIsAllDay(true);
                holidayEvent.setStartTime(toUtc(startLocal, userZone));
                holidayEvent.setEndTime(toUtc(endLocal, userZone));
                holidayEvent.setEventTimezone(userZone.getId());
                holidayEvent.setStartTimezone(userZone.getId());
                holidayEvent.setEndTimezone(userZone.getId());
                holidayEvent.setIsRepeating(false);
                holidayEvent.setRepeatType("None");
                holidayEvent.setEndOn(false);
                holidayEvent.setIsTodo(false);
                holidayEvent.setIsComplete(false);
                holidayEvent.setIsNotificationEnabled(false);
                holidayEvent.setNotificationMinutesBefore(15);
                holidayEvent.setSeriesId(holidayKey);

                toInsert.add(holidayEvent);
                existingHolidayKeys.add(holidayKey);
            }
        }

        if (!toInsert.isEmpty()) {
            events.addAll(eventRepository.saveAll(toInsert));
        }
    }



    private ZonedDateTime defaultRepeatLimit(ZonedDateTime baseStart, DailyEvent event) {
        if (isCustomRepeat(event)) {
            return switch (customRepeatFrequency(event)) {
                case "YEARLY" -> baseStart.plusYears(100);
                case "MONTHLY" -> baseStart.plusYears(2);
                default -> baseStart.plusYears(1);
            };
        }
        String repeatType = event.getRepeatType();
        if (repeatType == null) return baseStart.plusYears(1);
        return switch (repeatType) {
            case "Yearly" -> baseStart.plusYears(9);
            case "Monthly" -> baseStart.plusYears(2);
            default -> baseStart.plusYears(1);
        };
    }

    private ZonedDateTime advanceByRepeatType(ZonedDateTime base, String repeatType, int step) {
        if (repeatType == null) return base.plusYears(100);
        return switch (repeatType) {
            case "Daily" -> base.plusDays(step);
            case "Weekly" -> base.plusWeeks(step);
            case "Biweekly" -> base.plusWeeks(step * 2L);
            case "Monthly" -> base.plusMonths(step);
            case "Yearly" -> base.plusYears(step);
            default -> base.plusYears(100);
        };
    }

    private boolean isCustomRepeat(DailyEvent event) {
        return "CUSTOM".equalsIgnoreCase(event.getRepeatType());
    }

    private String customRepeatFrequency(DailyEvent event) {
        String frequency = event.getCustomRepeatFrequency();
        return frequency == null || frequency.isBlank()
                ? "WEEKLY"
                : frequency.trim().toUpperCase(Locale.ROOT);
    }

    private List<Integer> parseCustomRepeatNumbers(String value, int minimum, int maximum) {
        if (value == null || value.isBlank()) return null;
        List<Integer> parsed = new ArrayList<>();
        Set<Integer> unique = new HashSet<>();
        try {
            for (String token : value.split(",", -1)) {
                int number = Integer.parseInt(token.trim());
                if (number < minimum || number > maximum || !unique.add(number)) return null;
                parsed.add(number);
            }
        } catch (NumberFormatException exception) {
            return null;
        }
        return parsed.isEmpty() ? null : parsed;
    }

    private boolean hasValidCustomRepeatDays(DailyEvent event) {
        if (event.getRepeatDays() == null || event.getRepeatDays().isBlank()) return false;
        Set<String> selected = new HashSet<>();
        for (String token : event.getRepeatDays().split(",", -1)) {
            String normalized = token.trim().toUpperCase(Locale.ROOT);
            if (!CUSTOM_REPEAT_DAY_BY_TOKEN.containsKey(normalized) || !selected.add(normalized)) {
                return false;
            }
        }
        return !selected.isEmpty();
    }

    private boolean hasValidRepeatConfig(DailyEvent event) {
        if (!Boolean.TRUE.equals(event.getIsRepeating()) || !isCustomRepeat(event)) {
            return true;
        }
        String frequency = customRepeatFrequency(event);
        int interval = event.getCustomRepeatInterval() == null ? 1 : event.getCustomRepeatInterval();
        return switch (frequency) {
            case "YEARLY" -> interval >= 1 && interval <= 100
                    && parseCustomRepeatNumbers(event.getCustomRepeatMonths(), 1, 12) != null;
            case "MONTHLY" -> {
                boolean hasMonthDays = event.getCustomRepeatMonthDays() != null
                        && !event.getCustomRepeatMonthDays().isBlank();
                boolean hasWeekday = event.getCustomRepeatWeekOfMonth() != null
                        || event.getCustomRepeatWeekday() != null;
                boolean validMonthDays = hasMonthDays && !hasWeekday
                        && parseCustomRepeatNumbers(event.getCustomRepeatMonthDays(), 1, 31) != null;
                boolean validWeekday = !hasMonthDays
                        && event.getCustomRepeatWeekOfMonth() != null
                        && event.getCustomRepeatWeekOfMonth() >= 1
                        && event.getCustomRepeatWeekOfMonth() <= 4
                        && event.getCustomRepeatWeekday() != null
                        && CUSTOM_REPEAT_DAY_BY_TOKEN.containsKey(
                                event.getCustomRepeatWeekday().trim().toUpperCase(Locale.ROOT));
                yield interval >= 1 && interval <= 12 && (validMonthDays || validWeekday);
            }
            case "WEEKLY" -> interval >= 1 && interval <= 52 && hasValidCustomRepeatDays(event);
            case "DAILY" -> interval >= 1 && interval <= 365;
            default -> false;
        };
    }

    private void normalizeRepeatConfig(DailyEvent event) {
        if (!isCustomRepeat(event) || event.getCustomRepeatFrequency() == null
                || event.getCustomRepeatFrequency().isBlank()) {
            event.setRepeatDays(normalizedRepeatDays(event));
            return;
        }
        event.setCustomRepeatFrequency(customRepeatFrequency(event));
        if (event.getCustomRepeatInterval() == null) {
            event.setCustomRepeatInterval(1);
        }
        List<Integer> months = parseCustomRepeatNumbers(event.getCustomRepeatMonths(), 1, 12);
        List<Integer> monthDays = parseCustomRepeatNumbers(event.getCustomRepeatMonthDays(), 1, 31);
        event.setCustomRepeatMonths(months == null ? null : months.stream().sorted()
                .map(String::valueOf).collect(java.util.stream.Collectors.joining(",")));
        event.setCustomRepeatMonthDays(monthDays == null ? null : monthDays.stream().sorted()
                .map(String::valueOf).collect(java.util.stream.Collectors.joining(",")));
        if (event.getCustomRepeatWeekday() != null) {
            event.setCustomRepeatWeekday(event.getCustomRepeatWeekday().trim().toUpperCase(Locale.ROOT));
        }
        event.setRepeatDays("WEEKLY".equals(customRepeatFrequency(event))
                ? normalizedRepeatDays(event)
                : null);
    }

    private Set<DayOfWeek> customRepeatDays(DailyEvent event) {
        Set<DayOfWeek> days = new HashSet<>();
        if (event.getRepeatDays() == null) return days;
        for (String token : event.getRepeatDays().split(",")) {
            DayOfWeek day = CUSTOM_REPEAT_DAY_BY_TOKEN.get(token.trim().toUpperCase(Locale.ROOT));
            if (day != null) days.add(day);
        }
        return days;
    }

    private String normalizedRepeatDays(DailyEvent event) {
        if (!isCustomRepeat(event)) return null;
        if (event.getCustomRepeatFrequency() != null
                && !event.getCustomRepeatFrequency().isBlank()
                && !"WEEKLY".equals(customRepeatFrequency(event))) return null;
        Set<DayOfWeek> selected = customRepeatDays(event);
        return CUSTOM_REPEAT_DAY_ORDER.stream()
                .filter(selected::contains)
                .map(day -> CUSTOM_REPEAT_DAY_BY_TOKEN.entrySet().stream()
                        .filter(entry -> entry.getValue() == day)
                        .map(Map.Entry::getKey)
                        .findFirst()
                        .orElseThrow())
                .collect(java.util.stream.Collectors.joining(","));
    }

    private boolean matchesCustomRepeat(LocalDate date, LocalDate baseDate, DailyEvent event) {
        String frequency = customRepeatFrequency(event);
        int interval = event.getCustomRepeatInterval() == null ? 1 : event.getCustomRepeatInterval();
        return switch (frequency) {
            case "YEARLY" -> {
                int years = date.getYear() - baseDate.getYear();
                List<Integer> months = parseCustomRepeatNumbers(event.getCustomRepeatMonths(), 1, 12);
                int expectedDay = Math.min(baseDate.getDayOfMonth(), date.lengthOfMonth());
                yield years >= 0 && years % interval == 0
                        && months != null && months.contains(date.getMonthValue())
                        && date.getDayOfMonth() == expectedDay;
            }
            case "MONTHLY" -> {
                int monthsBetween = (date.getYear() - baseDate.getYear()) * 12
                        + date.getMonthValue() - baseDate.getMonthValue();
                List<Integer> monthDays = parseCustomRepeatNumbers(event.getCustomRepeatMonthDays(), 1, 31);
                boolean matchesDay = monthDays != null && monthDays.stream()
                        .anyMatch(day -> date.getDayOfMonth() == Math.min(day, date.lengthOfMonth()));
                boolean matchesWeekday = event.getCustomRepeatWeekOfMonth() != null
                        && event.getCustomRepeatWeekday() != null
                        && date.getDayOfWeek() == CUSTOM_REPEAT_DAY_BY_TOKEN.get(
                                event.getCustomRepeatWeekday().trim().toUpperCase(Locale.ROOT))
                        && (date.getDayOfMonth() - 1) / 7 + 1 == event.getCustomRepeatWeekOfMonth();
                yield monthsBetween >= 0 && monthsBetween % interval == 0
                        && (matchesDay || matchesWeekday);
            }
            case "WEEKLY" -> {
                LocalDate baseWeek = baseDate.minusDays(baseDate.getDayOfWeek().getValue() % 7);
                LocalDate occurrenceWeek = date.minusDays(date.getDayOfWeek().getValue() % 7);
                long weeks = (occurrenceWeek.toEpochDay() - baseWeek.toEpochDay()) / 7;
                yield weeks >= 0 && weeks % interval == 0
                        && customRepeatDays(event).contains(date.getDayOfWeek());
            }
            case "DAILY" -> {
                long days = date.toEpochDay() - baseDate.toEpochDay();
                yield days >= 0 && days % interval == 0;
            }
            default -> false;
        };
    }

    private void copyCustomRepeatFields(DailyEvent source, DailyEvent target) {
        target.setCustomRepeatFrequency(source.getCustomRepeatFrequency());
        target.setCustomRepeatInterval(source.getCustomRepeatInterval());
        target.setCustomRepeatMonths(source.getCustomRepeatMonths());
        target.setCustomRepeatMonthDays(source.getCustomRepeatMonthDays());
        target.setCustomRepeatWeekOfMonth(source.getCustomRepeatWeekOfMonth());
        target.setCustomRepeatWeekday(source.getCustomRepeatWeekday());
    }

    private int daysUntilCustomRepeatDay(ZonedDateTime start, Set<DayOfWeek> days) {
        for (int offset = 1; offset <= 7; offset++) {
            if (days.contains(start.plusDays(offset).getDayOfWeek())) return offset;
        }
        return 0;
    }

    private String defaultEventTitle(User user, String title) {
        if (title != null && !title.isBlank()) return title.trim();
        return "ja".equalsIgnoreCase(user.getLanguage()) ? "新規予定" : "New Event";
    }

    private void copyShiftPayrollFields(DailyEvent source, DailyEvent target) {
        target.setBreakMinutes(source.getBreakMinutes());
        target.setDeductionAmount(source.getDeductionAmount());
        target.setAllowanceType(source.getAllowanceType());
        target.setAllowanceAmount(source.getAllowanceAmount());
        target.setAllowanceEntries(source.getAllowanceEntries());
        target.setShiftSalary(source.getShiftSalary());
    }

    private boolean hasValidShiftPayrollFields(DailyEvent event) {
        Double shiftSalary = event.getShiftSalary();
        return event.getBreakMinutes() >= 0
                && event.getBreakMinutes() <= 1440
                && Double.isFinite(event.getDeductionAmount())
                && event.getDeductionAmount() >= 0
                && Set.of("NONE", "MEAL", "BONUS", "OTHER").contains(event.getAllowanceType())
                && Double.isFinite(event.getAllowanceAmount())
                && event.getAllowanceAmount() >= 0
                && event.getAllowanceEntries().stream().allMatch(entry ->
                        entry != null
                                && entry.getName() != null
                                && !entry.getName().isBlank()
                                && entry.getName().length() <= 80
                                && entry.getAmount() != null
                                && Double.isFinite(entry.getAmount())
                                && entry.getAmount() >= 0)
                && (shiftSalary == null || (Double.isFinite(shiftSalary) && shiftSalary >= 0));
    }

    private boolean hasValidNotificationTimes(DailyEvent event) {
        return event.getNotificationTimes().stream()
                .allMatch(minutes -> minutes != null && minutes >= 0);
    }

    private boolean sanitizeAndValidateText(DailyEvent event) {
        event.setTitle(TextInputRules.sanitize(event.getTitle()));
        event.setDescription(TextInputRules.sanitize(event.getDescription()));
        List<DailyEventAllowance> allowances = event.getAllowanceEntries();
        for (DailyEventAllowance allowance : allowances) {
            if (allowance != null) {
                allowance.setName(TextInputRules.sanitize(allowance.getName()));
            }
        }
        event.setAllowanceEntries(allowances);
        return TextInputRules.length(event.getTitle()) <= TextInputRules.EVENT_TITLE_MAX
                && TextInputRules.length(event.getDescription()) <= TextInputRules.EVENT_NOTES_MAX;
    }

    private void normalizeShiftSalary(DailyEvent event) {
        if (!"Job".equals(event.getEventType()) || event.getIsTodo()) {
            event.setIsPaidJob(false);
            event.setJobId(null);
            event.setShiftSalary(null);
            return;
        }
        if (!event.getIsPaidJob()) {
            event.setJobId(null);
            event.setShiftSalary(null);
            return;
        }
    }

    // 2. 新規イベント作成（isAllDayも含め、timezoneを保存し時刻をUTCに統一して保存）
    @PostMapping({"", "/"})
    public ResponseEntity<?> createEvent(
            @RequestHeader(value = "Authorization", required = false) String authHeader,
            @RequestBody DailyEvent event
    ) {
        Optional<User> userOpt = getAuthenticatedUser(authHeader);
        if (userOpt.isEmpty()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }

        User user = userOpt.get();
        if (!sanitizeAndValidateText(event)
                || !hasValidShiftPayrollFields(event)
                || !hasValidRepeatConfig(event)
                || !hasValidNotificationTimes(event)) {
            return ResponseEntity.badRequest().body(
                    Map.of("error", "Invalid event repeat, shift payroll, or notification fields"));
        }
        event.setNotificationTimes(event.getNotificationTimes());
        event.setNotificationMinutesBefore(event.getNotificationTimes().get(0));
        normalizeRepeatConfig(event);
        normalizeShiftSalary(event);
        if (event.getJobId() != null
                && jobRepository.findByIdAndUserId(event.getJobId(), user.getId()).isEmpty()) {
            if (securityAlertService != null && jobRepository.existsById(event.getJobId())) {
                securityAlertService.recordCrossUserAccess(
                        "job", event.getJobId(), user.getId(), "POST", "/api/events");
            }
            return ResponseEntity.badRequest().body(Map.of("error", "Job not found"));
        }
        event.setTitle(defaultEventTitle(user, event.getTitle()));
        ZoneId userDefaultZone = resolveZoneId(user.getTimezone(), ZoneOffset.UTC);
        ZoneId baseZone = resolveZoneId(event.getEventTimezone(), userDefaultZone);
        ZoneId startZone = resolveZoneId(event.getStartTimezone(), baseZone);
        ZoneId endZone = resolveZoneId(event.getEndTimezone(), startZone);

        if (Boolean.TRUE.equals(event.getIsTodo())) {
            boolean hasDue = event.getSetDue() != null ? event.getSetDue() : (event.getEndTime() != null);
            LocalDateTime dueUtc = null;
            if (hasDue) {
                LocalDateTime dueLocal = event.getEndTime() != null ? event.getEndTime() : LocalDateTime.now(endZone);
                dueUtc = toUtc(dueLocal, endZone);
            }
            event.setUserId(user.getId());
            event.setStartTime(null);
            event.setEndTime(dueUtc);
            event.setEventTimezone(endZone.getId());
            event.setStartTimezone(endZone.getId());
            event.setEndTimezone(endZone.getId());
            event.setIsRepeating(false);
            event.setRepeatType("None");
            event.setEndOn(false);
            event.setRepeatEndOn(null);
            event.setSeriesId(null);
            event.setIsTodo(true);

            TodoItem todo = new TodoItem();
            todo.setUserId(user.getId());
            todo.setTitle(event.getTitle());
            todo.setDescription(event.getDescription() != null ? event.getDescription() : "");
            todo.setCategory(event.getEventType() != null ? event.getEventType() : "Task");
            todo.setPriority("MEDIUM");
            todo.setIsFavorite(false);
            todo.setIsComplete(event.getIsComplete());
            todo.setSetDue(hasDue);
            todo.setDueTimeOn(hasDue && !event.getIsAllDay());
            todo.setDueDateTimeUtc(dueUtc);
            if (!hasDue) {
                todo.setDueTimeOn(false);
                todo.setReminderUtc(null);
                todo.setLinkedEventId(null);
                TodoItem savedTodo = todoRepository.save(todo);
                event.setSetDue(false);
                event.setLinkedTodoId(savedTodo.getId());
                return ResponseEntity.status(HttpStatus.CREATED).body(event);
            }
            event.setSetDue(true);
            DailyEvent savedEvent = eventRepository.save(event);
            todo.setLinkedEventId(savedEvent.getId());
            TodoItem savedTodo = todoRepository.save(todo);
            savedEvent.setLinkedTodoId(savedTodo.getId());
            savedEvent = eventRepository.save(savedEvent);

            return ResponseEntity.status(HttpStatus.CREATED).body(savedEvent);
        }

        if (!Boolean.TRUE.equals(event.getIsRepeating()) || event.getRepeatType() == null || event.getRepeatType().equals("None")) {
            event.setUserId(user.getId());
            event.setEventTimezone(startZone.getId());
            event.setStartTimezone(startZone.getId());
            event.setEndTimezone(endZone.getId());
            event.setStartTime(toUtc(event.getStartTime(), startZone));
            event.setEndTime(toUtc(event.getEndTime(), endZone));
            event.setRepeatEndOn(toUtc(event.getRepeatEndOn(), startZone));

            DailyEvent saved = eventRepository.save(event);
            return ResponseEntity.status(HttpStatus.CREATED).body(saved);
        }

        // 繰り返し予定の場合：eventZone上で日付を進めてから各回をUTCに変換して保存
        String seriesId = UUID.randomUUID().toString();
        List<DailyEvent> eventsToSave = new ArrayList<>();

        ZonedDateTime baseStart = ZonedDateTime.of(event.getStartTime(), startZone);
        ZonedDateTime baseEnd = ZonedDateTime.of(event.getEndTime(), endZone);
        ZonedDateTime limitDate = (Boolean.TRUE.equals(event.getEndOn()) && event.getRepeatEndOn() != null)
                ? ZonedDateTime.of(event.getRepeatEndOn(), startZone)
                : defaultRepeatLimit(baseStart, event);

        boolean customRepeat = isCustomRepeat(event);
        int safetyCount = 0;
        int dayOffset = 0;
        int occurrenceLimit = customRepeat ? 40000 : 366;
        while (safetyCount < occurrenceLimit) {
            ZonedDateTime currentStart = customRepeat
                    ? baseStart.plusDays(dayOffset)
                    : advanceByRepeatType(baseStart, event.getRepeatType(), safetyCount);
            ZonedDateTime currentEnd = customRepeat
                    ? baseEnd.plusDays(dayOffset)
                    : advanceByRepeatType(baseEnd, event.getRepeatType(), safetyCount);
            if (customRepeat) dayOffset++;
            if(currentStart.isAfter(limitDate)) break;
            if (customRepeat && !matchesCustomRepeat(
                    currentStart.toLocalDate(), baseStart.toLocalDate(), event)) continue;

            DailyEvent occurrence = new DailyEvent(
                    event.getTitle(),
                    event.getDescription(),
                    currentStart.withZoneSameInstant(ZoneOffset.UTC).toLocalDateTime(),
                    currentEnd.withZoneSameInstant(ZoneOffset.UTC).toLocalDateTime(),
                    event.getEventType(),
                    Boolean.TRUE.equals(event.getIsAllDay()),
                    true
            );
            occurrence.setUserId(user.getId());
            occurrence.setEventTimezone(startZone.getId());
            occurrence.setStartTimezone(startZone.getId());
            occurrence.setEndTimezone(endZone.getId());
            occurrence.setRepeatType(event.getRepeatType());
            occurrence.setRepeatDays(event.getRepeatDays());
            copyCustomRepeatFields(event, occurrence);
            occurrence.setEndOn(Boolean.TRUE.equals(event.getEndOn()));
            occurrence.setRepeatEndOn(toUtc(event.getRepeatEndOn(), startZone));
            occurrence.setSeriesId(seriesId);
            occurrence.setJobId(event.getJobId());
            occurrence.setIsPaidJob(event.getIsPaidJob());
            copyShiftPayrollFields(event, occurrence);
            occurrence.setIsNotificationEnabled(Boolean.TRUE.equals(event.getIsNotificationEnabled()));
            occurrence.setNotificationMinutesBefore(event.getNotificationMinutesBefore());
            occurrence.setNotificationTimes(event.getNotificationTimes());
            eventsToSave.add(occurrence);
            safetyCount++;
        }

        List<DailyEvent> savedList = eventRepository.saveAll(eventsToSave);
        return ResponseEntity.status(HttpStatus.CREATED).body(savedList);
    }

    // 3. イベント更新（isAllDayも含め、timezoneを保存し時刻をUTCに統一して保存）
    @PutMapping("/{id}")
    @Transactional
    public ResponseEntity<?> updateEvent(
            @RequestHeader(value = "Authorization", required = false) String authHeader,
            @PathVariable Long id,
            @RequestBody DailyEvent updatedEvent
    ) {
        Optional<User> userOpt = getAuthenticatedUser(authHeader);
        if (userOpt.isEmpty()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }

        User user = userOpt.get();
        if (!sanitizeAndValidateText(updatedEvent)
                || !hasValidShiftPayrollFields(updatedEvent)
                || !hasValidRepeatConfig(updatedEvent)
                || !hasValidNotificationTimes(updatedEvent)) {
            return ResponseEntity.badRequest().body(
                    Map.of("error", "Invalid event repeat, shift payroll, or notification fields"));
        }
        updatedEvent.setNotificationTimes(updatedEvent.getNotificationTimes());
        updatedEvent.setNotificationMinutesBefore(updatedEvent.getNotificationTimes().get(0));
        normalizeRepeatConfig(updatedEvent);
        normalizeShiftSalary(updatedEvent);
        if (updatedEvent.getJobId() != null
                && jobRepository.findByIdAndUserId(updatedEvent.getJobId(), user.getId()).isEmpty()) {
            if (securityAlertService != null && jobRepository.existsById(updatedEvent.getJobId())) {
                securityAlertService.recordCrossUserAccess(
                        "job", updatedEvent.getJobId(), user.getId(), "PUT", "/api/events/" + id);
            }
            return ResponseEntity.badRequest().body(Map.of("error", "Job not found"));
        }
        Optional<DailyEvent> existingOpt = eventRepository.findById(id);
        if (existingOpt.isEmpty() || !user.getId().equals(existingOpt.get().getUserId())) {
            if (existingOpt.isPresent() && securityAlertService != null) {
                securityAlertService.recordCrossUserAccess(
                        "event", id, user.getId(), "PUT", "/api/events/" + id);
            }
            return ResponseEntity.status(HttpStatus.NOT_FOUND).body(Map.of("error", "Event not found"));
        }

        DailyEvent existing = existingOpt.get();
        ZoneId userDefaultZone = resolveZoneId(user.getTimezone(), ZoneOffset.UTC);
        ZoneId baseZone = resolveZoneId(updatedEvent.getEventTimezone(), userDefaultZone);
        ZoneId startZone = resolveZoneId(updatedEvent.getStartTimezone(), baseZone);
        ZoneId endZone = resolveZoneId(updatedEvent.getEndTimezone(), startZone);
        if (Boolean.TRUE.equals(updatedEvent.getIsRepeating())
                && isCustomRepeat(updatedEvent)
                && "WEEKLY".equals(customRepeatFrequency(updatedEvent))) {
            Set<DayOfWeek> customDays = customRepeatDays(updatedEvent);
            ZonedDateTime requestedStart = ZonedDateTime.of(updatedEvent.getStartTime(), startZone);
            int daysToNextSelectedDay = customDays.contains(requestedStart.getDayOfWeek())
                    ? 0
                    : daysUntilCustomRepeatDay(requestedStart, customDays);
            if (daysToNextSelectedDay > 0) {
                updatedEvent.setStartTime(requestedStart.plusDays(daysToNextSelectedDay).toLocalDateTime());
                updatedEvent.setEndTime(
                        ZonedDateTime.of(updatedEvent.getEndTime(), endZone)
                                .plusDays(daysToNextSelectedDay)
                                .toLocalDateTime());
            }
        }
        LocalDateTime requestedStartUtc =
                updatedEvent.getStartTime() == null ? null : toUtc(updatedEvent.getStartTime(), startZone);
        LocalDateTime requestedEndUtc =
                updatedEvent.getEndTime() == null ? null : toUtc(updatedEvent.getEndTime(), endZone);
        boolean notificationScheduleChanged =
                !java.util.Objects.equals(existing.getStartTime(), requestedStartUtc)
                || !java.util.Objects.equals(existing.getEndTime(), requestedEndUtc)
                || existing.getIsNotificationEnabled()
                    != Boolean.TRUE.equals(updatedEvent.getIsNotificationEnabled())
                || !java.util.Objects.equals(existing.getNotificationTimes(), updatedEvent.getNotificationTimes());
        if (notificationScheduleChanged) {
            existing.setNotifiedAt(null);
            if (webPushService != null) {
                webPushService.invalidateEventOffsets(existing.getId());
            }
        }
        boolean shouldRepeat = Boolean.TRUE.equals(updatedEvent.getIsRepeating())
            && updatedEvent.getRepeatType() != null
            && !updatedEvent.getRepeatType().equals("None");

        existing.setTitle(defaultEventTitle(user, updatedEvent.getTitle()));
        existing.setDescription(updatedEvent.getDescription());
        existing.setEventType(updatedEvent.getEventType());
        existing.setIsAllDay(Boolean.TRUE.equals(updatedEvent.getIsAllDay()));
        existing.setIsNotificationEnabled(Boolean.TRUE.equals(updatedEvent.getIsNotificationEnabled()));
        existing.setNotificationMinutesBefore(updatedEvent.getNotificationMinutesBefore());
        existing.setNotificationTimes(updatedEvent.getNotificationTimes());
        existing.setRepeatDays(updatedEvent.getRepeatDays());
        copyCustomRepeatFields(updatedEvent, existing);
        existing.setJobId(updatedEvent.getJobId());
        existing.setIsPaidJob(updatedEvent.getIsPaidJob());
        copyShiftPayrollFields(updatedEvent, existing);

        if (Boolean.TRUE.equals(updatedEvent.getIsTodo())) {
            boolean hasDue = updatedEvent.getSetDue() != null ? updatedEvent.getSetDue() : (updatedEvent.getEndTime() != null);
            LocalDateTime dueUtc = null;
            if (hasDue) {
                LocalDateTime dueLocal = updatedEvent.getEndTime() != null ? updatedEvent.getEndTime() : LocalDateTime.now(endZone);
                dueUtc = toUtc(dueLocal, endZone);
            }
            existing.setStartTime(null);
            existing.setEndTime(hasDue ? dueUtc : null);
            existing.setIsAllDay(hasDue ? updatedEvent.getIsAllDay() : true);
            existing.setIsNotificationEnabled(hasDue && Boolean.TRUE.equals(updatedEvent.getIsNotificationEnabled()));
            existing.setEventTimezone(endZone.getId());
            existing.setStartTimezone(endZone.getId());
            existing.setEndTimezone(endZone.getId());
            existing.setIsRepeating(false);
            existing.setRepeatType("None");
            existing.setEndOn(false);
            existing.setRepeatEndOn(null);
            existing.setSeriesId(null);
            existing.setIsTodo(true);
            existing.setIsComplete(updatedEvent.getIsComplete());

            TodoItem linkedTodo = existing.getLinkedTodoId() != null
                    ? todoRepository.findByIdAndUserId(existing.getLinkedTodoId(), user.getId()).orElse(new TodoItem())
                    : todoRepository.findByLinkedEventIdAndUserId(existing.getId(), user.getId()).orElse(new TodoItem());
            if (!hasDue) {
                linkedTodo.setUserId(user.getId());
                linkedTodo.setTitle(existing.getTitle());
                linkedTodo.setDescription(existing.getDescription() != null ? existing.getDescription() : "");
                linkedTodo.setCategory(existing.getEventType() != null ? existing.getEventType() : "Task");
                linkedTodo.setIsComplete(existing.getIsComplete());
                linkedTodo.setSetDue(false);
                linkedTodo.setDueDateTimeUtc(null);
                linkedTodo.setDueTimeOn(false);
                linkedTodo.setReminderUtc(null);
                linkedTodo.setLinkedEventId(null);
                todoRepository.save(linkedTodo);
                eventRepository.delete(existing);
                return ResponseEntity.noContent().build();
            }
            linkedTodo.setUserId(user.getId());
            linkedTodo.setTitle(existing.getTitle());
            linkedTodo.setDescription(existing.getDescription() != null ? existing.getDescription() : "");
            linkedTodo.setCategory(existing.getEventType() != null ? existing.getEventType() : "Task");
            linkedTodo.setIsComplete(existing.getIsComplete());
            linkedTodo.setSetDue(hasDue);
            linkedTodo.setDueTimeOn(hasDue && !existing.getIsAllDay());
            linkedTodo.setDueDateTimeUtc(hasDue ? dueUtc : null);
            linkedTodo.setReminderUtc(null);
            linkedTodo.setLinkedEventId(existing.getId());

            TodoItem savedTodo = todoRepository.save(linkedTodo);
            existing.setLinkedTodoId(savedTodo.getId());
            DailyEvent savedEvent = eventRepository.save(existing);
            return ResponseEntity.ok(savedEvent);
        }

        if (existing.getIsTodo() || existing.getLinkedTodoId() != null) {
            if (existing.getLinkedTodoId() != null) {
                todoRepository.findByIdAndUserId(existing.getLinkedTodoId(), user.getId())
                        .ifPresent(todoRepository::delete);
            }
            existing.setIsTodo(false);
            existing.setLinkedTodoId(null);
            existing.setIsComplete(false);
        }

        existing.setEventTimezone(startZone.getId());
        existing.setStartTimezone(startZone.getId());
        existing.setEndTimezone(endZone.getId());
        existing.setStartTime(toUtc(updatedEvent.getStartTime(), startZone));
        existing.setEndTime(toUtc(updatedEvent.getEndTime(), endZone));
        existing.setIsRepeating(shouldRepeat);
        existing.setRepeatType(shouldRepeat ? updatedEvent.getRepeatType() : "None");
        existing.setEndOn(shouldRepeat && Boolean.TRUE.equals(updatedEvent.getEndOn()));
        existing.setRepeatEndOn(shouldRepeat ? toUtc(updatedEvent.getRepeatEndOn(), startZone) : null);
        existing.setIsNotificationEnabled(Boolean.TRUE.equals(updatedEvent.getIsNotificationEnabled()));
        existing.setNotificationMinutesBefore(updatedEvent.getNotificationMinutesBefore());
        existing.setNotificationTimes(updatedEvent.getNotificationTimes());

        if(!shouldRepeat){
            existing.setSeriesId(null);
            DailyEvent saved = eventRepository.save(existing);
            return ResponseEntity.ok(saved);
        }
        String oldSeriesId = existing.getSeriesId();
        String seriesId = (oldSeriesId == null || oldSeriesId.isBlank())
                ? UUID.randomUUID().toString()
                : oldSeriesId;
        existing.setSeriesId(seriesId);
        DailyEvent savedFirst = eventRepository.save(existing);

        if (oldSeriesId != null && !oldSeriesId.isBlank()) {
            List<DailyEvent> oldFutureOccurrences = eventRepository.findBySeriesIdAndUserId(oldSeriesId, user.getId()).stream()
                    .filter(e -> !e.getId().equals(savedFirst.getId()))
                    .filter(e -> e.getStartTime() != null && !e.getStartTime().isBefore(savedFirst.getStartTime()))
                    .toList();
            eventRepository.deleteAll(oldFutureOccurrences);
        }

        List<DailyEvent> additionalEvents = new ArrayList<>();
        ZonedDateTime baseStart = ZonedDateTime.of(updatedEvent.getStartTime(), startZone);
        ZonedDateTime baseEnd = ZonedDateTime.of(updatedEvent.getEndTime(), endZone);
        ZonedDateTime limitDate = (Boolean.TRUE.equals(updatedEvent.getEndOn()) && updatedEvent.getRepeatEndOn() != null)
                ? ZonedDateTime.of(updatedEvent.getRepeatEndOn(), startZone)
                : defaultRepeatLimit(baseStart, updatedEvent);

        boolean customRepeat = isCustomRepeat(updatedEvent);
        int safetyCount = 1;
        int dayOffset = 1;
        int occurrenceLimit = customRepeat ? 40000 : 366;
        while (safetyCount < occurrenceLimit) {
            ZonedDateTime currentStart = customRepeat
                    ? baseStart.plusDays(dayOffset)
                    : advanceByRepeatType(baseStart, updatedEvent.getRepeatType(), safetyCount);
            ZonedDateTime currentEnd = customRepeat
                    ? baseEnd.plusDays(dayOffset)
                    : advanceByRepeatType(baseEnd, updatedEvent.getRepeatType(), safetyCount);
            if (customRepeat) dayOffset++;
            if (currentStart.isAfter(limitDate)) break;
            if (customRepeat && !matchesCustomRepeat(
                    currentStart.toLocalDate(), baseStart.toLocalDate(), updatedEvent)) continue;

            String occurrenceTitle = existing.getTitle();
            if ("Birthday".equalsIgnoreCase(updatedEvent.getEventType())
                && "Yearly".equals(updatedEvent.getRepeatType())
                && user.getBirthday() != null
                && !user.getBirthday().isBlank()) {
                try {                   
                    LocalDate birthDate = LocalDate.parse(user.getBirthday().trim());
                    occurrenceTitle = authService.buildBirthdayTitle(user, birthDate, currentStart.getYear());
                } catch (Exception ignored) {}
            }
            DailyEvent occurrence = new DailyEvent(
                    occurrenceTitle,
                    updatedEvent.getDescription(),
                    currentStart.withZoneSameInstant(ZoneOffset.UTC).toLocalDateTime(),
                    currentEnd.withZoneSameInstant(ZoneOffset.UTC).toLocalDateTime(),
                    updatedEvent.getEventType(),
                    Boolean.TRUE.equals(updatedEvent.getIsAllDay()),
                    true
            );
            occurrence.setUserId(user.getId());
            occurrence.setEventTimezone(startZone.getId());
            occurrence.setStartTimezone(startZone.getId());
            occurrence.setEndTimezone(endZone.getId());
            occurrence.setRepeatType(updatedEvent.getRepeatType());
            occurrence.setRepeatDays(updatedEvent.getRepeatDays());
            copyCustomRepeatFields(updatedEvent, occurrence);
            occurrence.setEndOn(Boolean.TRUE.equals(updatedEvent.getEndOn()));
            occurrence.setRepeatEndOn(toUtc(updatedEvent.getRepeatEndOn(), startZone));
            occurrence.setSeriesId(seriesId);
            occurrence.setJobId(updatedEvent.getJobId());
            occurrence.setIsPaidJob(updatedEvent.getIsPaidJob());
            copyShiftPayrollFields(updatedEvent, occurrence);
            occurrence.setIsNotificationEnabled(Boolean.TRUE.equals(updatedEvent.getIsNotificationEnabled()));
            occurrence.setNotificationMinutesBefore(updatedEvent.getNotificationMinutesBefore());
            occurrence.setNotificationTimes(updatedEvent.getNotificationTimes());

            additionalEvents.add(occurrence);
            safetyCount++;
        }

        if (!additionalEvents.isEmpty()) {
            eventRepository.saveAll(additionalEvents);
        }
        return ResponseEntity.ok(savedFirst);
    }

    // 4. 単一イベント削除
    @DeleteMapping("/{id}")
    public ResponseEntity<?> deleteEvent(
            @RequestHeader(value = "Authorization", required = false) String authHeader,
            @PathVariable Long id
    ) {
        Optional<User> userOpt = getAuthenticatedUser(authHeader);
        if (userOpt.isEmpty()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }

        Optional<DailyEvent> existingOpt = eventRepository.findById(id);
        if (existingOpt.isEmpty() || !userOpt.get().getId().equals(existingOpt.get().getUserId())) {
            if (existingOpt.isPresent() && securityAlertService != null) {
                securityAlertService.recordCrossUserAccess(
                        "event", id, userOpt.get().getId(), "DELETE", "/api/events/" + id);
            }
            return ResponseEntity.status(HttpStatus.NOT_FOUND).body(Map.of("error", "Event not found"));
        }
        
        DailyEvent toDelete = existingOpt.get();
        if (toDelete.getLinkedTodoId() != null) {
            todoRepository.findByIdAndUserId(toDelete.getLinkedTodoId(), userOpt.get().getId())
                    .ifPresent(todoRepository::delete);
        }

        eventRepository.delete(toDelete);
        return ResponseEntity.noContent().build();
    }

    // 5. 繰り返しイベントの以降一括削除
    @DeleteMapping("/future/{id}")
    @Transactional
    public ResponseEntity<?> deleteFutureEvents(
            @RequestHeader(value = "Authorization", required = false) String authHeader,
            @PathVariable Long id
    ) {
        Optional<User> userOpt = getAuthenticatedUser(authHeader);
        if (userOpt.isEmpty()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }

        Long userId = userOpt.get().getId();
        Optional<DailyEvent> targetOpt = eventRepository.findById(id);
        if (targetOpt.isEmpty() || !userId.equals(targetOpt.get().getUserId())) {
            if (targetOpt.isPresent() && securityAlertService != null) {
                securityAlertService.recordCrossUserAccess(
                        "event", id, userId, "DELETE", "/api/events/future/" + id);
            }
            return ResponseEntity.status(HttpStatus.NOT_FOUND).body(Map.of("error", "Event not found"));
        }

        DailyEvent target = targetOpt.get();
        if (target.getSeriesId() == null) {
            eventRepository.delete(target);
            return ResponseEntity.noContent().build();
        }

        eventRepository.deleteBySeriesIdAndStartTimeGreaterThanEqualAndUserId(
            target.getSeriesId(), target.getStartTime(), userId);
        return ResponseEntity.noContent().build();
    }
}