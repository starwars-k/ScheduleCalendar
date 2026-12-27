package com.keito.calendar_backend;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.*;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.time.LocalDateTime;
import java.util.*;

@RestController
@RequestMapping("/api/event-types")
public class EventTypeController {
    private static final Set<String> SYSTEM_KEYS = Set.of("Task", "Job", "Birthday", "Class", "Personal");
    private static final Set<String> LOCKED_KEYS = Set.of("Task", "Job", "Birthday");
    private static final String[] DEFAULT_NAMES = {"Task", "Job", "Class", "Birthday", "Personal"};
    private static final String[] DEFAULT_COLORS = {"#448AFF", "#69F0AE", "#FFAB40", "#FF4081", "#E040FB"};

    @Autowired private AuthService authService;
    @Autowired private UserRepository userRepository;
    @Autowired private UserEventTypeRepository repository;
    @Autowired private EventRepository eventRepository;
    @Autowired(required = false) private WebPushService webPushService;

    private Optional<User> authenticatedUser(String authHeader) {
        if (authHeader == null || !authHeader.startsWith("Bearer ")) return Optional.empty();
        return authService.parseUserIdFromToken(authHeader.substring(7)).flatMap(userRepository::findById);
    }

    private void notifyPushCacheDirty() {
        if (webPushService != null) webPushService.markDirty();
    }

    private boolean japanese(String acceptLanguage) {
        return acceptLanguage != null && acceptLanguage.toLowerCase(Locale.ROOT).startsWith("ja");
    }

    private ResponseEntity<?> error(HttpStatus status, String code, String ja, String en, String acceptLanguage) {
        return ResponseEntity.status(status).body(Map.of("code", code, "error", japanese(acceptLanguage) ? ja : en));
    }

    private boolean reservedName(String name) {
        String n = name.toLowerCase(Locale.ROOT);
        return Set.of("holiday", "seasonal", "holidays & seasonal", "祝日", "行事", "祝日・行事",
                "task", "todo", "タスク", "job", "仕事", "birthday", "誕生日").contains(n);
    }

    private String validateName(String name, String acceptLanguage) {
        String sanitized = TextInputRules.sanitize(name);
        if (sanitized == null || sanitized.trim().isEmpty()) {
            return japanese(acceptLanguage) ? "名前を入力してください。" : "Name is required.";
        }
        sanitized = sanitized.trim();
        if (sanitized.codePointCount(0, sanitized.length()) > TextInputRules.EVENT_TYPE_NAME_MAX) {
            return japanese(acceptLanguage) ? "イベントタイプ名は32文字以内で入力してください。" : "Event type name must be 32 characters or fewer.";
        }
        if (reservedName(sanitized)) {
            return japanese(acceptLanguage) ? "この名前は予約されています。" : "This name is reserved.";
        }
        return null;
    }

    private Map<String, Object> dto(UserEventType row, Long userId) {
        boolean locked = LOCKED_KEYS.contains(row.getTypeKey());
        boolean editableBuiltIn = Set.of("Class", "Personal").contains(row.getTypeKey());
        boolean custom = row.getTypeKey().startsWith("custom_");
        return Map.of(
                "id", row.getId(),
                "typeKey", row.getTypeKey(),
                "name", row.getName(),
                "colorHex", row.getColorHex(),
                "isRenamed", row.isRenamed(),
                "sortOrder", row.getSortOrder(),
                "canRename", !locked,
                "canDelete", !locked,
                "usageCount", eventRepository.countByUserIdAndEventTypeIgnoreCase(userId, row.getName())
        );
    }

    private List<Map<String, Object>> dtoList(List<UserEventType> rows, Long userId) {
        return rows.stream().map(row -> dto(row, userId)).toList();
    }

    private UserEventType makeRow(Long userId, String key, String name, String color, boolean renamed, int sort) {
        UserEventType row = new UserEventType();
        row.setUserId(userId);
        row.setTypeKey(key);
        row.setName(name);
        row.setColorHex(color);
        row.setIsRenamed(renamed);
        row.setSortOrder(sort);
        LocalDateTime now = LocalDateTime.now();
        row.setCreatedAt(now);
        row.setUpdatedAt(now);
        return repository.save(row);
    }

    @GetMapping
    @Transactional
    public ResponseEntity<?> getAll(@RequestHeader(value = "Authorization", required = false) String authHeader,
                                    @RequestHeader(value = "Accept-Language", required = false) String acceptLanguage) {
        Optional<User> userOpt = authenticatedUser(authHeader);
        if (userOpt.isEmpty()) return error(HttpStatus.UNAUTHORIZED, "UNAUTHORIZED", "認証が必要です。", "Authentication required.", acceptLanguage);
        User user = userOpt.get();
        List<UserEventType> rows = repository.findByUserIdOrderBySortOrderAscIdAsc(user.getId());
        if (rows.isEmpty()) {
            for (int i = 0; i < DEFAULT_NAMES.length; i++) {
                makeRow(user.getId(), DEFAULT_NAMES[i], DEFAULT_NAMES[i], DEFAULT_COLORS[i], false, i);
            }
            rows = repository.findByUserIdOrderBySortOrderAscIdAsc(user.getId());
        }
        Set<String> known = new HashSet<>();
        for (UserEventType row : rows) known.add(row.getName().toLowerCase(Locale.ROOT));
        List<String> distinct = eventRepository.findDistinctEventTypesByUserId(user.getId());
        int nextSort = rows.stream().mapToInt(UserEventType::getSortOrder).max().orElse(4) + 1;
        int palette = 0;
        for (String type : distinct) {
            if (type == null || Set.of("Task","Job","Birthday","Class","Personal","Holiday","Seasonal").contains(type)
                    || known.contains(type.toLowerCase(Locale.ROOT))) continue;
            String color = DEFAULT_COLORS[palette++ % DEFAULT_COLORS.length];
            makeRow(user.getId(), "custom_" + UUID.randomUUID(), type.trim(), color, true, nextSort++);
            known.add(type.toLowerCase(Locale.ROOT));
        }
        rows = repository.findByUserIdOrderBySortOrderAscIdAsc(user.getId());
        return ResponseEntity.ok(dtoList(rows, user.getId()));
    }

    @PostMapping
    @Transactional
    public ResponseEntity<?> create(@RequestHeader(value = "Authorization", required = false) String authHeader,
                                    @RequestHeader(value = "Accept-Language", required = false) String acceptLanguage,
                                    @RequestBody Map<String, Object> body) {
        Optional<User> userOpt = authenticatedUser(authHeader);
        if (userOpt.isEmpty()) return error(HttpStatus.UNAUTHORIZED, "UNAUTHORIZED", "認証が必要です。", "Authentication required.", acceptLanguage);
        String name = body.get("name") == null ? null : TextInputRules.sanitize(body.get("name").toString());
        String validation = validateName(name, acceptLanguage);
        if (validation != null) return error(HttpStatus.BAD_REQUEST, "VALIDATION_ERROR", validation, validation, acceptLanguage);
        name = name.trim();
        for (UserEventType row : repository.findByUserIdOrderBySortOrderAscIdAsc(userOpt.get().getId())) {
            if (row.getName().equalsIgnoreCase(name)) return error(HttpStatus.CONFLICT, "CONFLICT", "同名のイベントタイプが既にあります。", "An event type with this name already exists.", acceptLanguage);
        }
        String color = body.get("colorHex") == null ? "#9E9E9E" : body.get("colorHex").toString().toUpperCase(Locale.ROOT);
        if (!color.matches("^#[0-9A-Fa-f]{6}$")) return error(HttpStatus.BAD_REQUEST, "VALIDATION_ERROR", "色の形式が不正です。", "Invalid color format.", acceptLanguage);
        for (UserEventType row : repository.findByUserIdOrderBySortOrderAscIdAsc(userOpt.get().getId())) {
            if (row.getColorHex().equalsIgnoreCase(color)) return error(HttpStatus.CONFLICT, "COLOR_IN_USE", "この色は他のイベントタイプで使用されています。", "This color is already used by another event type.", acceptLanguage);
        }
        int sort = repository.findByUserIdOrderBySortOrderAscIdAsc(userOpt.get().getId()).stream().mapToInt(UserEventType::getSortOrder).max().orElse(4) + 1;
        UserEventType row = makeRow(userOpt.get().getId(), "custom_" + UUID.randomUUID(), name, color, true, sort);
        notifyPushCacheDirty();
        return ResponseEntity.status(HttpStatus.CREATED).body(dto(row, userOpt.get().getId()));
    }

    @PutMapping("/{id}")
    @Transactional
    public ResponseEntity<?> update(@RequestHeader(value = "Authorization", required = false) String authHeader,
                                    @RequestHeader(value = "Accept-Language", required = false) String acceptLanguage,
                                    @PathVariable Long id, @RequestBody Map<String, Object> body) {
        Optional<User> userOpt = authenticatedUser(authHeader);
        if (userOpt.isEmpty()) return error(HttpStatus.UNAUTHORIZED, "UNAUTHORIZED", "認証が必要です。", "Authentication required.", acceptLanguage);
        Optional<UserEventType> rowOpt = repository.findByIdAndUserId(id, userOpt.get().getId());
        if (rowOpt.isEmpty()) return error(HttpStatus.NOT_FOUND, "NOT_FOUND", "イベントタイプが見つかりません。", "Event type not found.", acceptLanguage);
        UserEventType row = rowOpt.get();
        String oldName = row.getName();
        if (body.containsKey("colorHex") && body.get("colorHex") != null) {
            String color = body.get("colorHex").toString().toUpperCase(Locale.ROOT);
            if (!color.matches("^#[0-9A-Fa-f]{6}$")) return error(HttpStatus.BAD_REQUEST, "VALIDATION_ERROR", "色の形式が不正です。", "Invalid color format.", acceptLanguage);
            for (UserEventType other : repository.findByUserIdOrderBySortOrderAscIdAsc(userOpt.get().getId())) {
                if (!other.getId().equals(row.getId()) && other.getColorHex().equalsIgnoreCase(color)) return error(HttpStatus.CONFLICT, "COLOR_IN_USE", "この色は他のイベントタイプで使用されています。", "This color is already used by another event type.", acceptLanguage);
            }
            row.setColorHex(color);
        }
        if (body.containsKey("name") && body.get("name") != null) {
            String name = TextInputRules.sanitize(body.get("name").toString()).trim();
            if (!name.equals(oldName)) {
                if (LOCKED_KEYS.contains(row.getTypeKey())) return error(HttpStatus.BAD_REQUEST, "VALIDATION_ERROR", "このイベントタイプの名前は変更できません。", "This event type name cannot be changed.", acceptLanguage);
                String validation = validateName(name, acceptLanguage);
                if (validation != null) return error(HttpStatus.BAD_REQUEST, "VALIDATION_ERROR", validation, validation, acceptLanguage);
                for (UserEventType other : repository.findByUserIdOrderBySortOrderAscIdAsc(userOpt.get().getId())) {
                    if (!other.getId().equals(row.getId()) && other.getName().equalsIgnoreCase(name)) return error(HttpStatus.CONFLICT, "CONFLICT", "同名のイベントタイプが既にあります。", "An event type with this name already exists.", acceptLanguage);
                }
                row.setName(name);
                row.setIsRenamed(true);
                eventRepository.renameEventTypeForUser(userOpt.get().getId(), oldName, name);
                notifyPushCacheDirty();
            }
        }
        row.setUpdatedAt(LocalDateTime.now());
        repository.save(row);
        return ResponseEntity.ok(dto(row, userOpt.get().getId()));
    }

    @DeleteMapping("/{id}")
    @Transactional
    public ResponseEntity<?> delete(@RequestHeader(value = "Authorization", required = false) String authHeader,
                                    @RequestHeader(value = "Accept-Language", required = false) String acceptLanguage,
                                    @PathVariable Long id) {
        Optional<User> userOpt = authenticatedUser(authHeader);
        if (userOpt.isEmpty()) return error(HttpStatus.UNAUTHORIZED, "UNAUTHORIZED", "認証が必要です。", "Authentication required.", acceptLanguage);
        Optional<UserEventType> rowOpt = repository.findByIdAndUserId(id, userOpt.get().getId());
        if (rowOpt.isEmpty()) return error(HttpStatus.NOT_FOUND, "NOT_FOUND", "イベントタイプが見つかりません。", "Event type not found.", acceptLanguage);
        UserEventType row = rowOpt.get();
        if (LOCKED_KEYS.contains(row.getTypeKey())) return error(HttpStatus.BAD_REQUEST, "VALIDATION_ERROR", "このイベントタイプは削除できません。", "This event type cannot be deleted.", acceptLanguage);
        if (eventRepository.countByUserIdAndEventTypeIgnoreCase(userOpt.get().getId(), row.getName()) > 0) {
            return error(HttpStatus.CONFLICT, "CONFLICT",
                    "このイベントタイプは既存の予定で使用されているため削除できません。",
                    "Cannot delete this event type because it is used by existing events.", acceptLanguage);
        }
        repository.delete(row);
        notifyPushCacheDirty();
        return ResponseEntity.noContent().build();
    }

    @PostMapping("/reset")
    @Transactional
    public ResponseEntity<?> reset(@RequestHeader(value = "Authorization", required = false) String authHeader,
                                   @RequestHeader(value = "Accept-Language", required = false) String acceptLanguage) {
        Optional<User> userOpt = authenticatedUser(authHeader);
        if (userOpt.isEmpty()) return error(HttpStatus.UNAUTHORIZED, "UNAUTHORIZED", "認証が必要です。", "Authentication required.", acceptLanguage);
        Long userId = userOpt.get().getId();
        List<UserEventType> rows = repository.findByUserIdOrderBySortOrderAscIdAsc(userId);
        for (UserEventType row : rows) {
            if ((row.getTypeKey().equals("Class") || row.getTypeKey().equals("Personal")) && row.isRenamed()) {
                String defaultName = row.getTypeKey();
                eventRepository.renameEventTypeForUser(userId, row.getName(), defaultName);
            }
        }
        eventRepository.resetCustomEventTypesToPersonal(userId);
        repository.deleteByUserId(userId);
        repository.flush();
        List<UserEventType> resetRows = new ArrayList<>();
        for (int i = 0; i < DEFAULT_NAMES.length; i++) {
            resetRows.add(makeRow(userId, DEFAULT_NAMES[i], DEFAULT_NAMES[i], DEFAULT_COLORS[i], false, i));
        }
        notifyPushCacheDirty();
        return ResponseEntity.ok(dtoList(resetRows, userId));
    }
}
