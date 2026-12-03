package com.keito.calendar_backend;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.IOException;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class TriageSettingsService {
    private static final List<String> CATEGORY_NAMES = List.of(
            "Bug Report", "UI / Design Improvement", "Feature Request", "General Inquiry");
    private static final List<String> SCOPE_NAMES = List.of("Calendar", "To-Do List", "Payroll", "Settings");

    private final TriageSettingsRepository repository;
    private final ObjectMapper objectMapper;

    public TriageSettingsService(TriageSettingsRepository repository, ObjectMapper objectMapper) {
        this.repository = repository;
        this.objectMapper = objectMapper;
    }

    @Transactional
    public TriageSettings getCurrent() {
        return repository.findById(1).orElseGet(() -> {
            TriageSettings defaults = new TriageSettings();
            defaults.setId(1);
            return repository.save(defaults);
        });
    }

    public TriageSettings readForAnalysis() {
        return repository.findById(1).orElseGet(TriageSettings::new);
    }

    @Transactional
    public Map<String, Object> update(JsonNode input) {
        if (input == null || !input.isObject()) {
            throw new IllegalArgumentException("Settings payload must be a JSON object");
        }
        TriageSettings settings = getCurrent();
        setBoolean(input, "auto_update_enabled", settings::setAutoUpdateEnabled);

        JsonNode categories = input.get("target_categories");
        if (categories != null) {
            List<String> values = validateStringList(categories, CATEGORY_NAMES, "target_categories");
            settings.setAllowBugReport(values.contains("Bug Report"));
            settings.setAllowUiChange(values.contains("UI / Design Improvement"));
            settings.setAllowFeatureRequest(values.contains("Feature Request"));
            settings.setAllowGeneralInquiry(values.contains("General Inquiry"));
        } else {
            setBoolean(input, "allow_bug_report", settings::setAllowBugReport);
            setBoolean(input, "allow_ui_change", settings::setAllowUiChange);
            setBoolean(input, "allow_feature_request", settings::setAllowFeatureRequest);
            setBoolean(input, "allow_general_inquiry", settings::setAllowGeneralInquiry);
        }

        JsonNode scopes = input.get("target_feature_scopes");
        if (scopes != null) {
            List<String> values = validateStringList(scopes, SCOPE_NAMES, "target_feature_scopes");
            settings.setScopeCalendar(values.contains("Calendar"));
            settings.setScopeTodo(values.contains("To-Do List"));
            settings.setScopePayroll(values.contains("Payroll"));
            settings.setScopeSettings(values.contains("Settings"));
        } else {
            setBoolean(input, "scope_calendar", settings::setScopeCalendar);
            setBoolean(input, "scope_todo", settings::setScopeTodo);
            setBoolean(input, "scope_payroll", settings::setScopePayroll);
            setBoolean(input, "scope_settings", settings::setScopeSettings);
        }

        JsonNode excludeSupport = input.has("exclude_account_support")
                ? input.get("exclude_account_support")
                : input.get("exclude_personal_account_support");
        if (excludeSupport != null) {
            setBoolean(excludeSupport, settings::setExcludeAccountSupport, "exclude_account_support");
        }
        setLength(input, "min_subject_length", settings::setMinSubjectLength, 200);
        setLength(input, "min_details_length", settings::setMinDetailsLength, 10000);
        if (input.has("custom_rules")) {
            settings.setCustomRules(validateCustomRules(input.get("custom_rules")));
        }
        return response(repository.save(settings));
    }

    public Map<String, Object> response(TriageSettings settings) {
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("id", settings.getId());
        result.put("auto_update_enabled", settings.isAutoUpdateEnabled());
        result.put("allow_bug_report", settings.isAllowBugReport());
        result.put("allow_ui_change", settings.isAllowUiChange());
        result.put("allow_feature_request", settings.isAllowFeatureRequest());
        result.put("allow_general_inquiry", settings.isAllowGeneralInquiry());
        result.put("scope_calendar", settings.isScopeCalendar());
        result.put("scope_todo", settings.isScopeTodo());
        result.put("scope_payroll", settings.isScopePayroll());
        result.put("scope_settings", settings.isScopeSettings());
        result.put("exclude_account_support", settings.isExcludeAccountSupport());
        result.put("exclude_personal_account_support", settings.isExcludeAccountSupport());
        result.put("min_subject_length", settings.getMinSubjectLength());
        result.put("min_details_length", settings.getMinDetailsLength());
        result.put("target_categories", categoryList(settings));
        result.put("target_feature_scopes", scopeList(settings));
        result.put("custom_rules", parseCustomRules(settings.getCustomRules()));
        return result;
    }

    public List<Map<String, Object>> parseCustomRules(String json) {
        try {
            return objectMapper.readValue(json, new TypeReference<>() {});
        } catch (IOException exception) {
            throw new IllegalStateException("Stored triage custom rules are invalid JSON", exception);
        }
    }

    private static List<String> categoryList(TriageSettings settings) {
        List<String> values = new ArrayList<>();
        if (settings.isAllowBugReport()) values.add("Bug Report");
        if (settings.isAllowUiChange()) values.add("UI / Design Improvement");
        if (settings.isAllowFeatureRequest()) values.add("Feature Request");
        if (settings.isAllowGeneralInquiry()) values.add("General Inquiry");
        return values;
    }

    private static List<String> scopeList(TriageSettings settings) {
        List<String> values = new ArrayList<>();
        if (settings.isScopeCalendar()) values.add("Calendar");
        if (settings.isScopeTodo()) values.add("To-Do List");
        if (settings.isScopePayroll()) values.add("Payroll");
        if (settings.isScopeSettings()) values.add("Settings");
        return values;
    }

    private static List<String> validateStringList(JsonNode node, List<String> allowed, String name) {
        if (!node.isArray()) {
            throw new IllegalArgumentException(name + " must be an array");
        }
        List<String> values = new ArrayList<>();
        for (JsonNode value : node) {
            if (!value.isTextual() || !allowed.contains(value.asText())) {
                throw new IllegalArgumentException(name + " contains an unsupported value");
            }
            if (!values.contains(value.asText())) values.add(value.asText());
        }
        return values;
    }

    private static void setBoolean(JsonNode input, String name, BooleanSetter setter) {
        if (input.has(name)) setBoolean(input.get(name), setter, name);
    }

    private static void setBoolean(JsonNode value, BooleanSetter setter, String name) {
        if (value == null || !value.isBoolean()) {
            throw new IllegalArgumentException(name + " must be a boolean");
        }
        setter.set(value.asBoolean());
    }

    private static void setLength(
            JsonNode input,
            String name,
            IntegerSetter setter,
            int max
    ) {
        if (!input.has(name)) return;
        JsonNode value = input.get(name);
        if (value == null || !value.isIntegralNumber() || value.asInt() < 1 || value.asInt() > max) {
            throw new IllegalArgumentException(name + " must be an integer between 1 and " + max);
        }
        setter.set(value.asInt());
    }

    private String validateCustomRules(JsonNode rules) {
        if (rules == null || !rules.isArray() || rules.size() > 100) {
            throw new IllegalArgumentException("custom_rules must be an array of at most 100 rules");
        }
        for (JsonNode rule : rules) {
            if (!rule.isObject() || !rule.path("instruction").isTextual()
                    || rule.path("instruction").asText().isBlank()
                    || rule.path("instruction").asText().length() > 2000) {
                throw new IllegalArgumentException("Each custom rule must have a non-empty instruction of 2000 characters or fewer");
            }
            if (rule.has("enabled") && !rule.get("enabled").isBoolean()) {
                throw new IllegalArgumentException("Custom rule enabled must be a boolean");
            }
            if (rule.has("action") && !List.of("copilot-auto-update", "needs-owner-approval")
                    .contains(rule.get("action").asText())) {
                throw new IllegalArgumentException("Custom rule action is unsupported");
            }
        }
        try {
            return objectMapper.writeValueAsString(rules);
        } catch (IOException exception) {
            throw new IllegalArgumentException("custom_rules could not be serialized", exception);
        }
    }

    @FunctionalInterface
    private interface BooleanSetter {
        void set(boolean value);
    }

    @FunctionalInterface
    private interface IntegerSetter {
        void set(int value);
    }
}
