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

    @Column(name = "auto_update_enabled", nullable = false, columnDefinition = "boolean default true")
    private boolean autoUpdateEnabled = true;
    @Column(name = "allow_bug_report", nullable = false, columnDefinition = "boolean default true")
    private boolean allowBugReport = true;
    @Column(name = "allow_ui_change", nullable = false, columnDefinition = "boolean default true")
    private boolean allowUiChange = true;
    @Column(name = "allow_feature_request", nullable = false, columnDefinition = "boolean default false")
    private boolean allowFeatureRequest;
    @Column(name = "allow_general_inquiry", nullable = false, columnDefinition = "boolean default true")
    private boolean allowGeneralInquiry = true;
    @Column(name = "scope_calendar", nullable = false, columnDefinition = "boolean default true")
    private boolean scopeCalendar = true;
    @Column(name = "scope_todo", nullable = false, columnDefinition = "boolean default true")
    private boolean scopeTodo = true;
    @Column(name = "scope_payroll", nullable = false, columnDefinition = "boolean default true")
    private boolean scopePayroll = true;
    @Column(name = "scope_settings", nullable = false, columnDefinition = "boolean default false")
    private boolean scopeSettings;
    @Column(name = "exclude_account_support", nullable = false, columnDefinition = "boolean default true")
    private boolean excludeAccountSupport = true;
    @Column(name = "min_subject_length", nullable = false, columnDefinition = "integer default 5")
    private int minSubjectLength = 5;
    @Column(name = "min_details_length", nullable = false, columnDefinition = "integer default 20")
    private int minDetailsLength = 20;
    @Column(name = "custom_rules", nullable = false, columnDefinition = "text default '[]'")
    private String customRules = "[]";

    public TriageSettings() {}

    public Integer getId() { return id; }
    public void setId(Integer id) { this.id = id; }
    public boolean isAutoUpdateEnabled() { return autoUpdateEnabled; }
    public void setAutoUpdateEnabled(boolean value) { autoUpdateEnabled = value; }
    public boolean isAllowBugReport() { return allowBugReport; }
    public void setAllowBugReport(boolean value) { allowBugReport = value; }
    public boolean isAllowUiChange() { return allowUiChange; }
    public void setAllowUiChange(boolean value) { allowUiChange = value; }
    public boolean isAllowFeatureRequest() { return allowFeatureRequest; }
    public void setAllowFeatureRequest(boolean value) { allowFeatureRequest = value; }
    public boolean isAllowGeneralInquiry() { return allowGeneralInquiry; }
    public void setAllowGeneralInquiry(boolean value) { allowGeneralInquiry = value; }
    public boolean isScopeCalendar() { return scopeCalendar; }
    public void setScopeCalendar(boolean value) { scopeCalendar = value; }
    public boolean isScopeTodo() { return scopeTodo; }
    public void setScopeTodo(boolean value) { scopeTodo = value; }
    public boolean isScopePayroll() { return scopePayroll; }
    public void setScopePayroll(boolean value) { scopePayroll = value; }
    public boolean isScopeSettings() { return scopeSettings; }
    public void setScopeSettings(boolean value) { scopeSettings = value; }
    public boolean isExcludeAccountSupport() { return excludeAccountSupport; }
    public void setExcludeAccountSupport(boolean value) { excludeAccountSupport = value; }
    public int getMinSubjectLength() { return minSubjectLength; }
    public void setMinSubjectLength(int value) { minSubjectLength = value; }
    public int getMinDetailsLength() { return minDetailsLength; }
    public void setMinDetailsLength(int value) { minDetailsLength = value; }
    public String getCustomRules() { return customRules; }
    public void setCustomRules(String value) { customRules = value; }
}
