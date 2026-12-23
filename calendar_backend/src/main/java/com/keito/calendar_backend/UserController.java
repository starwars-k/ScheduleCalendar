package com.keito.calendar_backend;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import com.keito.calendar_backend.AuthService;
import com.keito.calendar_backend.EventRepository;
import com.keito.calendar_backend.User;
import com.keito.calendar_backend.UserRepository;

import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;

@RestController
@RequestMapping("/api/user")
public class UserController {

    private final UserRepository userRepository;
    private final EventRepository eventRepository;
    private final AuthService authService;
    @org.springframework.beans.factory.annotation.Autowired(required = false)
    private WebPushService webPushService;

    private void notifyPushCacheDirty() {
        if (webPushService != null) webPushService.markDirty();
    }

    public UserController(
            UserRepository userRepository,
            EventRepository eventRepository,
            AuthService authService
    ) {
        this.userRepository = userRepository;
        this.eventRepository = eventRepository;
        this.authService = authService;
    }

    private Optional<User> getAuthenticatedUser(String authHeader) {
        if (authHeader == null || !authHeader.startsWith("Bearer ")) {
            return Optional.empty();
        }
        String token = authHeader.substring(7);
        return authService.parseUserIdFromToken(token)
                .flatMap(userRepository::findById);
    }

    private Map<String, Object> buildSettingsResponse(User user) {
        Map<String, Object> res = new java.util.HashMap<>();
        res.put("username", user.getUsername());
        res.put("email", user.getEmail() != null ? user.getEmail() : "");
        res.put("birthday", user.getBirthday() != null ? user.getBirthday() : "");
        res.put("currency", user.getCurrency() != null ? user.getCurrency() : "USD");
        res.put("appIconStyle", user.getAppIconStyle());
        res.put("timezone", user.getTimezone());
        res.put("language", user.getLanguage());
        res.put("seasonalEventCountries", user.getSeasonalEventCountries() == null ? null :
                user.getSeasonalEventCountries().isBlank() ? List.of() :
                List.of(user.getSeasonalEventCountries().split(",")).stream()
                        .map(String::trim).filter(s -> !s.isEmpty()).toList());
        res.put("enableTodoList", user.isEnableTodoList());
        res.put("enablePayroll", user.isEnablePayroll());
        res.put("enableNotifications", user.isEnableNotifications());
        res.put("showBirthdayAge", user.isShowBirthdayAge());
        res.put("taxEnabled", user.isTaxEnabled());
        res.put("taxRatePercent", user.getTaxRatePercent());
        res.put("fixedMonthlyDeduction", user.getFixedMonthlyDeduction());
        res.put("payrollTargetAmount", user.getPayrollTargetAmount());
        res.put("payrollTargetPeriod", user.getPayrollTargetPeriod());
        res.put("monthlyPayrollTarget", user.getMonthlyPayrollTarget());
        res.put("yearlyPayrollTarget", user.getYearlyPayrollTarget());
        res.put("setupComplete", user.isSetupComplete());
        return res;
    }

    private List<String> parseSeasonalCountries(Object value) {
        List<String> values;
        if (value instanceof List<?> list) {
            values = list.stream().map(Object::toString).toList();
        } else if (value instanceof String countries) {
            values = countries.isBlank() ? List.of() : List.of(countries.split(",", -1));
        } else {
            throw new IllegalArgumentException("seasonalEventCountries must be a list or comma-separated string");
        }
        Set<String> valid = Set.of("JP", "US", "GB", "KR", "AU");
        List<String> normalized = values.stream().map(String::trim)
                .map(String::toUpperCase).distinct().toList();
        if (!valid.containsAll(normalized)) {
            throw new IllegalArgumentException("Unsupported seasonal event country");
        }
        return normalized;
    }

    @GetMapping("/settings")
    public ResponseEntity<?> getSettings(
            @RequestHeader(value = "Authorization", required = false) String authHeader
    ) {
        Optional<User> userOpt = getAuthenticatedUser(authHeader);
        if (userOpt.isEmpty()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }
        return ResponseEntity.ok(buildSettingsResponse(userOpt.get()));
    }

    @PutMapping("/settings")
    public ResponseEntity<?> updateSettings(
            @RequestHeader(value = "Authorization", required = false) String authHeader,
            @RequestBody Map<String, Object> request
    ) {
        Optional<User> userOpt = getAuthenticatedUser(authHeader);
        if (userOpt.isEmpty()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }

        User user = userOpt.get();

        if (request.containsKey("seasonalEventCountries")) {
            if (request.get("seasonalEventCountries") == null) {
                user.setSeasonalEventCountries(null);
            } else {
                try {
                    user.setSeasonalEventCountries(String.join(",",
                            parseSeasonalCountries(request.get("seasonalEventCountries"))));
                } catch (IllegalArgumentException e) {
                    return ResponseEntity.badRequest().body(Map.of("error", e.getMessage()));
                }
            }
        }

        // 1. タイムゾーン更新 & 既存イベントの時刻変換
        if (request.get("timezone") != null) {
            String newTimezoneStr = request.get("timezone").toString().trim();
            try {
                ZoneId validZone = ZoneId.of(newTimezoneStr);
                user.setTimezone(validZone.getId());
            } catch (Exception e) {
                return ResponseEntity.badRequest().body(Map.of("error", "Invalid timezone: " + newTimezoneStr));
            }
        }

        // 2. 言語設定更新
        if (request.get("language") != null) {
            String lang = request.get("language").toString().trim();
            if (lang.equals("en") || lang.equals("ja")) {
                user.setLanguage(lang);
            } else {
                return ResponseEntity.badRequest().body(Map.of("error", "Unsupported language: " + lang));
            }
        }

        if (request.get("appIconStyle") != null) {
            String appIconStyle = request.get("appIconStyle").toString().trim();
            if (!Set.of("classic", "white", "black", "slate", "sand", "green").contains(appIconStyle)) {
                return ResponseEntity.badRequest().body(Map.of(
                        "error", "Unsupported appIconStyle: " + appIconStyle));
            }
            user.setAppIconStyle(appIconStyle);
        }

        // 3. 追加予定機能（To-Doリスト・給与計算）のオンオフ更新
        if (request.get("enableTodoList") instanceof Boolean todoFlag) {
            user.setEnableTodoList(todoFlag);
        }
        if (request.get("enablePayroll") instanceof Boolean payrollFlag) {
            user.setEnablePayroll(payrollFlag);
        }
        if (request.get("enableNotifications") instanceof Boolean notificationsFlag) {
            user.setEnableNotifications(notificationsFlag);
        }
        if (request.get("showBirthdayAge") instanceof Boolean showBirthdayAge) {
            user.setShowBirthdayAge(showBirthdayAge);
        }
        if (request.containsKey("taxEnabled")) {
            if (!(request.get("taxEnabled") instanceof Boolean taxEnabled)) {
                return ResponseEntity.badRequest().body(Map.of("error", "taxEnabled must be a boolean"));
            }
            user.setTaxEnabled(taxEnabled);
        }
        Double taxRatePercent = readNonNegativeNumber(request, "taxRatePercent");
        if (request.containsKey("taxRatePercent") && taxRatePercent == null) {
            return ResponseEntity.badRequest().body(Map.of("error", "taxRatePercent must be a number from 0 to 100"));
        }
        if (taxRatePercent != null && taxRatePercent > 100) {
            return ResponseEntity.badRequest().body(Map.of("error", "taxRatePercent must be a number from 0 to 100"));
        }
        if (taxRatePercent != null) {
            user.setTaxRatePercent(taxRatePercent);
        }
        Double fixedMonthlyDeduction = readNonNegativeNumber(request, "fixedMonthlyDeduction");
        if (request.containsKey("fixedMonthlyDeduction") && fixedMonthlyDeduction == null) {
            return ResponseEntity.badRequest().body(Map.of("error", "fixedMonthlyDeduction must be zero or greater"));
        }
        if (fixedMonthlyDeduction != null) {
            user.setFixedMonthlyDeduction(fixedMonthlyDeduction);
        }
        Double payrollTargetAmount = readNonNegativeNumber(request, "payrollTargetAmount");
        if (request.containsKey("payrollTargetAmount") && payrollTargetAmount == null) {
            return ResponseEntity.badRequest().body(Map.of("error", "payrollTargetAmount must be zero or greater"));
        }
        if (payrollTargetAmount != null) {
            user.setPayrollTargetAmount(payrollTargetAmount);
        }
        boolean hasMonthlyKey = request.containsKey("monthlyPayrollTarget");
        boolean hasYearlyKey = request.containsKey("yearlyPayrollTarget");
        Double monthlyTarget = readNonNegativeNumber(request, "monthlyPayrollTarget");
        Double yearlyTarget = readNonNegativeNumber(request, "yearlyPayrollTarget");
        if (hasMonthlyKey && request.get("monthlyPayrollTarget") != null && monthlyTarget == null) {
            return ResponseEntity.badRequest().body(Map.of("error", "monthlyPayrollTarget must be zero or greater"));
        }
        if (hasYearlyKey && request.get("yearlyPayrollTarget") != null && yearlyTarget == null) {
            return ResponseEntity.badRequest().body(Map.of("error", "yearlyPayrollTarget must be zero or greater"));
        }
        if (hasMonthlyKey || hasYearlyKey) {
            if (monthlyTarget != null && yearlyTarget == null) {
                yearlyTarget = monthlyTarget * 12.0;
            } else if (yearlyTarget != null && monthlyTarget == null) {
                monthlyTarget = yearlyTarget / 12.0;
            }
            if (monthlyTarget != null) {
                user.setMonthlyPayrollTarget(monthlyTarget);
                user.setPayrollTargetAmount(monthlyTarget);
            }
            if (yearlyTarget != null) {
                user.setYearlyPayrollTarget(yearlyTarget);
            }
        }
        if (request.containsKey("payrollTargetPeriod")) {
            String payrollTargetPeriod = request.get("payrollTargetPeriod") instanceof String value
                    ? value.trim().toUpperCase()
                    : "";
            if (!Set.of("MONTHLY", "YEARLY").contains(payrollTargetPeriod)) {
                return ResponseEntity.badRequest().body(Map.of(
                        "error", "payrollTargetPeriod must be MONTHLY or YEARLY"));
            }
            user.setPayrollTargetPeriod(payrollTargetPeriod);
        }

        user.setSetupComplete(true);
        userRepository.save(user);
        notifyPushCacheDirty();
        authService.syncWelcomeEventTimezone(user);
        authService.ensureBirthdayEventForUser(user);

        return ResponseEntity.ok(buildSettingsResponse(user));
    }

    private Double readNonNegativeNumber(Map<String, Object> request, String key) {
        if (!(request.get(key) instanceof Number number)) {
            return null;
        }
        double value = number.doubleValue();
        return Double.isFinite(value) && value >= 0 ? value : null;
    }
}
