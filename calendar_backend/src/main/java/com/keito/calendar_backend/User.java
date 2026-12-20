package com.keito.calendar_backend;

import com.fasterxml.jackson.annotation.JsonIgnore;
import jakarta.persistence.*;
import java.time.LocalDateTime;

@Entity
@Table(name = "users")
public class User {
    
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false, unique = true)
    private String username;

    @Column(unique = true)
    private String email;

    @Column(nullable = false)
    private String passwordHash;

    private String timezone = "UTC";

    private String language = "en";

    @Column(name = "seasonal_event_countries")
    private String seasonalEventCountries;

    @Column(nullable = false, columnDefinition = "boolean default true")
    private Boolean enableTodoList = true;

    @Column(nullable = false, columnDefinition = "boolean default true")
    private Boolean enableNotification = true;

    @Column(nullable = false, columnDefinition = "boolean default true")
    private Boolean enablePayroll = true;

    @Column(nullable = false, columnDefinition = "boolean default true")
    private boolean showBirthdayAge = true;

    @Column(nullable = false, columnDefinition = "boolean default true")
    private boolean enableNotifications = true;

    @Column(length = 10)
    private String birthday;

    @Column(nullable = false, length = 8, columnDefinition = "varchar(8) default 'USD'")
    private String currency = "USD";

    @Column(name = "app_icon_style", nullable = false, length = 16,
            columnDefinition = "varchar(16) default 'classic'")
    private String appIconStyle = "classic";

    @Column(name = "tax_enabled", nullable = false, columnDefinition = "boolean default true")
    private boolean taxEnabled = true;

    @Column(name = "tax_rate_percent")
    private Double taxRatePercent = 0.0;

    @Column(name = "fixed_monthly_deduction")
    private Double fixedMonthlyDeduction = 0.0;

    @Column(name = "payroll_target_amount")
    private Double payrollTargetAmount = 1000.0;

    @Column(name = "monthly_payroll_target")
    private Double monthlyPayrollTarget;

    @Column(name = "yearly_payroll_target")
    private Double yearlyPayrollTarget;

    @Column(name = "payroll_target_period", nullable = false, length = 10,
            columnDefinition = "varchar(10) default 'MONTHLY'")
    private String payrollTargetPeriod = "MONTHLY";

    @Column(nullable = false, columnDefinition = "boolean default false")
    private Boolean setupComplete = false;

    @Column(name = "created_at", nullable = false, updatable = false,columnDefinition = "timestamp default CURRENT_TIMESTAMP")
    private java.time.LocalDateTime createdAt;

    @jakarta.persistence.PrePersist
    protected void onCreate() {
        if (this.createdAt == null) {
            this.createdAt = java.time.LocalDateTime.now();
        }
    }

    public User() {}

    public User(String username, String passwordHash) {
        this.username = username;
        this.passwordHash = passwordHash;
    }

    public Long getId() {return id;}
    public void setId(Long id) {this.id = id;}
    
    public String getUsername() {return username;}
    public void setUsername(String username) {this.username = username;}

    public String getEmail() {return email;}
    public void setEmail(String email) {this.email = email;}
    
    @JsonIgnore
    public String getPasswordHash() {return passwordHash;}
    public void setPasswordHash(String passwordHash) {this.passwordHash = passwordHash;}

    public String getTimezone() {return timezone != null ? timezone : "UTC";}
    public void setTimezone(String timezone) {this.timezone = timezone;}

    public String getLanguage() {return language != null ? language : "en";}
    public void setLanguage(String language) {this.language = language;}

    public String getSeasonalEventCountries() {return seasonalEventCountries;}
    public void setSeasonalEventCountries(String seasonalEventCountries) {
        this.seasonalEventCountries = seasonalEventCountries;
    }

    public boolean isEnableTodoList() {return Boolean.TRUE.equals(enableTodoList);}
    public Boolean getEnableTodoList() {return enableTodoList;}
    public void setEnableTodoList(Boolean enableTodoList) {this.enableTodoList = enableTodoList;}

    public boolean isEnablePayroll() {return Boolean.TRUE.equals(enablePayroll);}
    public Boolean getEnableNotification() {return enableNotification;}
    public void setEnableNotification(Boolean enableNotification) {this.enableNotification = enableNotification;}

    public Boolean getEnablePayroll() {return enablePayroll;}
    public void setEnablePayroll(Boolean enablePayroll) {this.enablePayroll = enablePayroll;}

    public boolean isShowBirthdayAge() {return showBirthdayAge;}
    public void setShowBirthdayAge(boolean showBirthdayAge) {this.showBirthdayAge = showBirthdayAge;}

    public boolean isEnableNotifications() {return enableNotifications;}
    public void setEnableNotifications(boolean enableNotifications) {this.enableNotifications = enableNotifications;}

    public String getBirthday() {return birthday;}
    public void setBirthday(String birthday) {this.birthday = birthday;}

    public String getCurrency() {return currency;}
    public void setCurrency(String currency) {this.currency = currency;}

    public String getAppIconStyle() {
        return appIconStyle == null || appIconStyle.isBlank() ? "classic" : appIconStyle;
    }
    public void setAppIconStyle(String appIconStyle) {this.appIconStyle = appIconStyle;}

    public boolean isTaxEnabled() { return taxEnabled; }
    public void setTaxEnabled(boolean taxEnabled) { this.taxEnabled = taxEnabled; }

    public double getTaxRatePercent() {
        return taxRatePercent != null
                ? taxRatePercent
                : "JPY".equals(getCurrency()) ? 10.21 : 0.0;
    }
    public void setTaxRatePercent(double taxRatePercent) { this.taxRatePercent = taxRatePercent; }

    public double getFixedMonthlyDeduction() {
        return fixedMonthlyDeduction == null ? 0.0 : fixedMonthlyDeduction;
    }
    public void setFixedMonthlyDeduction(double fixedMonthlyDeduction) {
        this.fixedMonthlyDeduction = fixedMonthlyDeduction;
    }

    public double getPayrollTargetAmount() {
        return payrollTargetAmount != null
                ? payrollTargetAmount
                : "JPY".equals(getCurrency()) ? 50000.0 : 1000.0;
    }
    public void setPayrollTargetAmount(double payrollTargetAmount) {
        this.payrollTargetAmount = payrollTargetAmount;
    }

    public double getMonthlyPayrollTarget() {
        return monthlyPayrollTarget != null
                ? monthlyPayrollTarget
                : getPayrollTargetAmount();
    }
    public void setMonthlyPayrollTarget(double monthlyPayrollTarget) {
        this.monthlyPayrollTarget = monthlyPayrollTarget;
    }

    public double getYearlyPayrollTarget() {
        return yearlyPayrollTarget != null
                ? yearlyPayrollTarget
                : getMonthlyPayrollTarget() * 12.0;
    }
    public void setYearlyPayrollTarget(double yearlyPayrollTarget) {
        this.yearlyPayrollTarget = yearlyPayrollTarget;
    }

    public String getPayrollTargetPeriod() {
        return payrollTargetPeriod == null ? "MONTHLY" : payrollTargetPeriod;
    }
    public void setPayrollTargetPeriod(String payrollTargetPeriod) {
        this.payrollTargetPeriod = payrollTargetPeriod;
    }

    public boolean isSetupComplete() {return Boolean.TRUE.equals(setupComplete);}
    public Boolean getSetupComplete() {return setupComplete;}
    public void setSetupComplete(Boolean setupComplete) {this.setupComplete = setupComplete;}
}
