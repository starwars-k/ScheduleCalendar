package com.keito.calendar_backend;

import com.fasterxml.jackson.databind.JsonNode;
import java.util.Map;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;
import java.util.LinkedHashMap;

@Service
public class TriageSettingsService {
    private final TriageSettingsRepository repository;

    public TriageSettingsService(TriageSettingsRepository repository) {
        this.repository = repository;
    }

    @Transactional
    public TriageSettings getCurrent() {
        return repository.findById(1).orElseGet(() -> {
            TriageSettings defaults = new TriageSettings();
            defaults.setId(1);
            return repository.save(defaults);
        });
    }

    @Transactional
    public Map<String, Object> update(JsonNode input) {
        if (input == null || !input.isObject()) {
            throw new IllegalArgumentException("Settings payload must be a JSON object");
        }
        TriageSettings settings = getCurrent();
        JsonNode autoUpdateEnabled = input.has("autoUpdateEnabled")
                ? input.get("autoUpdateEnabled")
                : input.get("auto_update_enabled");
        if (autoUpdateEnabled != null) {
            if (!autoUpdateEnabled.isBoolean()) {
                throw new IllegalArgumentException("autoUpdateEnabled must be a boolean");
            }
            if (autoUpdateEnabled.asBoolean()) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Automatic updates are permanently disabled");
            }
        }
        settings.setAutoUpdateEnabled(false);
        JsonNode securityAlertsEnabled = input.has("securityAlertsEnabled")
                ? input.get("securityAlertsEnabled")
                : input.get("security_alerts_enabled");
        if (securityAlertsEnabled != null) {
            if (!securityAlertsEnabled.isBoolean()) {
                throw new IllegalArgumentException("securityAlertsEnabled must be a boolean");
            }
            settings.setSecurityAlertsEnabled(securityAlertsEnabled.asBoolean());
        }
        JsonNode securityAlertEmail = input.has("securityAlertEmail")
                ? input.get("securityAlertEmail")
                : input.get("security_alert_email");
        if (securityAlertEmail != null) {
            if (!securityAlertEmail.isTextual()) {
                throw new IllegalArgumentException("securityAlertEmail must be text");
            }
            String value = securityAlertEmail.asText().trim();
            if (!value.isEmpty() && (value.length() > 255
                    || !value.matches("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$"))) {
                throw new IllegalArgumentException("securityAlertEmail must be a valid email address");
            }
            settings.setSecurityAlertEmail(value);
        }
        return response(repository.save(settings));
    }

    public Map<String, Object> response(TriageSettings settings) {
        LinkedHashMap<String, Object> response = new LinkedHashMap<>();
        response.put("id", settings.getId());
        response.put("autoUpdateEnabled", false);
        response.put("securityAlertsEnabled", settings.isSecurityAlertsEnabled());
        response.put("securityAlertEmail", settings.getSecurityAlertEmail() == null ? "" : settings.getSecurityAlertEmail());
        return response;
    }
}
