package com.keito.calendar_backend;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "triage_settings")
public class TriageSettings {
    @Id
    private Integer id = 1;

    @Column(name = "auto_update_enabled", nullable = false, columnDefinition = "boolean default false")
    private boolean autoUpdateEnabled = false;

    @Column(name = "security_alerts_enabled", nullable = false, columnDefinition = "boolean default false")
    private boolean securityAlertsEnabled = false;

    @Column(name = "security_alert_email", nullable = false, length = 255, columnDefinition = "varchar(255) default ''")
    private String securityAlertEmail = "";

    public TriageSettings() {}

    public Integer getId() { return id; }
    public void setId(Integer id) { this.id = id; }
    public boolean isAutoUpdateEnabled() { return autoUpdateEnabled; }
    public void setAutoUpdateEnabled(boolean value) { autoUpdateEnabled = value; }
    public boolean isSecurityAlertsEnabled() { return securityAlertsEnabled; }
    public void setSecurityAlertsEnabled(boolean value) { securityAlertsEnabled = value; }
    public String getSecurityAlertEmail() { return securityAlertEmail; }
    public void setSecurityAlertEmail(String value) { securityAlertEmail = value == null ? "" : value; }
}
