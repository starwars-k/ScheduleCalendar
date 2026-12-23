package com.keito.calendar_backend;

import jakarta.persistence.*;

import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.List;

import com.fasterxml.jackson.annotation.JsonProperty;
import com.fasterxml.jackson.annotation.JsonFormat;
import org.hibernate.annotations.ColumnDefault;
import org.hibernate.annotations.Fetch;
import org.hibernate.annotations.FetchMode;

@Entity
@Table(
    name = "daily_events",
    indexes = {
        @Index(name = "idx_daily_events_user_id", columnList = "user_id"),
        @Index(name = "idx_daily_events_series_id", columnList = "user_id, series_id"),
        @Index(name = "idx_daily_events_user_job", columnList = "user_id, job_id"),
    }
)

public class DailyEvent {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;
    @Column(name = "user_id")
    private Long userId;
    private String title;
    @JsonProperty("isAllDay")
    private boolean isAllDay;
    @JsonFormat(shape = JsonFormat.Shape.STRING, pattern = "yyyy-MM-dd'T'HH:mm:ss.SSS")
    private LocalDateTime startTime;
    @JsonFormat(shape = JsonFormat.Shape.STRING, pattern = "yyyy-MM-dd'T'HH:mm:ss.SSS")
    private LocalDateTime endTime;
    @JsonProperty("timezone")
    private String eventTimezone = "UTC";
    @JsonProperty("startTimezone")
    private String startTimezone = "UTC";
    @JsonProperty("endTimezone")
    private String endTimezone = "UTC";
    @JsonProperty("isRepeating")
    private boolean isRepeating;
    private String repeatType;
    private String repeatDays;
    @Column(name = "custom_repeat_frequency")
    private String customRepeatFrequency;
    @Column(name = "custom_repeat_interval")
    private Integer customRepeatInterval;
    @Column(name = "custom_repeat_months")
    private String customRepeatMonths;
    @Column(name = "custom_repeat_month_days")
    private String customRepeatMonthDays;
    @Column(name = "custom_repeat_week_of_month")
    private Integer customRepeatWeekOfMonth;
    @Column(name = "custom_repeat_weekday")
    private String customRepeatWeekday;
    private boolean endOn;
    @JsonFormat(shape = JsonFormat.Shape.STRING, pattern = "yyyy-MM-dd'T'HH:mm:ss.SSS")
    private LocalDateTime repeatEndOn;
    private String description;
    private String eventType;
    private String seriesId;
    @Column(name = "job_id")
    private Long jobId;
    @JsonProperty ("isPaidJob")
    @Column(name = "is_paid_job", nullable = false, columnDefinition = "boolean default true")
    private boolean isPaidJob = true;
    @Column(name = "break_minutes", columnDefinition = "integer default 0")
    private Integer breakMinutes = 0;
    @Column(name = "deduction_amount", columnDefinition = "double precision default 0")
    private Double deductionAmount = 0.0;
    @Column(name = "allowance_type", length = 32)
    @ColumnDefault("'NONE'")
    private String allowanceType = "NONE";
    @Column(name = "allowance_amount", columnDefinition = "double precision default 0")
    private Double allowanceAmount = 0.0;
    @ElementCollection(fetch = FetchType.EAGER)
    @Fetch (FetchMode.SUBSELECT)
    @CollectionTable(
            name = "daily_event_allowances",
            joinColumns = @JoinColumn(name = "event_id"))
    @OrderColumn(name = "allowance_order")
    private List<DailyEventAllowance> allowanceEntries = new ArrayList<>();
    @Column(name = "shift_salary")
    private Double shiftSalary;
    @JsonProperty("isTodo")
    @Column(nullable = false, columnDefinition = "boolean default false")
    private boolean isTodo = false;
    @Transient
    @JsonProperty("setDue")
    private Boolean setDue;
    private Long linkedTodoId;
    @JsonProperty("isComplete")
    @Column(nullable = false, columnDefinition = "boolean default false")
    private boolean isComplete = false;

    @JsonProperty("isNotificationEnabled")
    @Column(nullable = false, columnDefinition = "boolean default false")
    private boolean isNotificationEnabled = false;

    @Column(nullable = false, columnDefinition = "integer default 15")
    private Integer notificationMinutesBefore = 15;

    @ElementCollection(fetch = FetchType.EAGER)
    @Fetch (FetchMode.SUBSELECT)
    @CollectionTable(
            name = "daily_event_notification_times",
            joinColumns = @JoinColumn(name = "event_id"))
    @Column(name = "minutes_before", nullable = false)
    private List<Integer> notificationTimes = new ArrayList<>();

    @Column(name = "notified_at")
    private LocalDateTime notifiedAt;
  
    public DailyEvent(){}
    
    public DailyEvent(String title, String description, LocalDateTime startTime, LocalDateTime endTime, String eventType, boolean isAllDay, boolean isRepeating){
        this.title = title;
        this.description = description;
        this.startTime = startTime;
        this.endTime = endTime;
        this.eventType = eventType;
        this.isRepeating = isRepeating;
        this.isAllDay = isAllDay;
    }

    public Long getId() {return id;}
    public void setId(Long id) {this.id = id;}

    public Long getUserId() {return userId;}
    public void setUserId(Long userId) {this.userId = userId;}

    public String getTitle() {return title;}
    public void setTitle(String title) {this.title = title;}

    public String getDescription() {return description;}
    public void setDescription(String description) {this.description = description;}

    public LocalDateTime getStartTime() {return startTime;}
    public void setStartTime(LocalDateTime startTime) {this.startTime = startTime;}

    public LocalDateTime getEndTime() {return endTime;}
    public void setEndTime(LocalDateTime endTime) {this.endTime = endTime;}
    
    public boolean getIsRepeating(){return isRepeating;}
    public void setIsRepeating(boolean isRepeating){this.isRepeating = isRepeating;}

    public boolean getIsAllDay() {return isAllDay;}
    public void setIsAllDay(boolean isAllDay) {this.isAllDay = isAllDay;}

    public String getRepeatType(){return repeatType;}
    public void setRepeatType(String repeatType){this.repeatType = repeatType;}

    public String getRepeatDays() { return repeatDays; }
    public void setRepeatDays(String repeatDays) { this.repeatDays = repeatDays; }

    public String getCustomRepeatFrequency() { return customRepeatFrequency; }
    public void setCustomRepeatFrequency(String customRepeatFrequency) { this.customRepeatFrequency = customRepeatFrequency; }

    public Integer getCustomRepeatInterval() { return customRepeatInterval; }
    public void setCustomRepeatInterval(Integer customRepeatInterval) { this.customRepeatInterval = customRepeatInterval; }

    public String getCustomRepeatMonths() { return customRepeatMonths; }
    public void setCustomRepeatMonths(String customRepeatMonths) { this.customRepeatMonths = customRepeatMonths; }

    public String getCustomRepeatMonthDays() { return customRepeatMonthDays; }
    public void setCustomRepeatMonthDays(String customRepeatMonthDays) { this.customRepeatMonthDays = customRepeatMonthDays; }

    public Integer getCustomRepeatWeekOfMonth() { return customRepeatWeekOfMonth; }
    public void setCustomRepeatWeekOfMonth(Integer customRepeatWeekOfMonth) { this.customRepeatWeekOfMonth = customRepeatWeekOfMonth; }

    public String getCustomRepeatWeekday() { return customRepeatWeekday; }
    public void setCustomRepeatWeekday(String customRepeatWeekday) { this.customRepeatWeekday = customRepeatWeekday; }

    public boolean getEndOn(){return endOn;}
    public void setEndOn(boolean endOn){this.endOn = endOn;}

    public LocalDateTime getRepeatEndOn(){return repeatEndOn;}
    public void setRepeatEndOn(LocalDateTime repeatEndOn){this.repeatEndOn = repeatEndOn;}

    public String getEventType() {return eventType;}
    public void setEventType(String eventType) {this.eventType = eventType;}

    public String getSeriesId(){return seriesId;}
    public void setSeriesId(String seriesId){this.seriesId = seriesId;}

    public Long getJobId() { return jobId; }
    public void setJobId(Long jobId) { this.jobId = jobId; }

    public boolean getIsPaidJob() { return isPaidJob; }
    public void setIsPaidJob(boolean isPaidJob) { this.isPaidJob = isPaidJob; }

    public Integer getBreakMinutes() { return breakMinutes != null ? breakMinutes : 0; }
    public void setBreakMinutes(Integer breakMinutes) { this.breakMinutes = breakMinutes != null ? breakMinutes : 0; }

    public Double getDeductionAmount() { return deductionAmount != null ? deductionAmount : 0.0; }
    public void setDeductionAmount(Double deductionAmount) { this.deductionAmount = deductionAmount != null ? deductionAmount : 0.0; }

    public String getAllowanceType() { return allowanceType != null ? allowanceType : "NONE"; }
    public void setAllowanceType(String allowanceType) { this.allowanceType = allowanceType != null ? allowanceType : "NONE"; }

    public Double getAllowanceAmount() { return allowanceAmount != null ? allowanceAmount : 0.0; }
    public void setAllowanceAmount(Double allowanceAmount) { this.allowanceAmount = allowanceAmount != null ? allowanceAmount : 0.0; }

    public List<DailyEventAllowance> getAllowanceEntries() {
        return allowanceEntries == null ? List.of() : new ArrayList<>(allowanceEntries);
    }

    public void setAllowanceEntries(List<DailyEventAllowance> allowanceEntries) {
        this.allowanceEntries = allowanceEntries == null
                ? new ArrayList<>()
                : new ArrayList<>(allowanceEntries);
    }

    public Double getShiftSalary() { return shiftSalary; }
    public void setShiftSalary(Double shiftSalary) { this.shiftSalary = shiftSalary; }

    public String getEventTimezone(){return eventTimezone;}
    public void setEventTimezone(String eventTimezone){this.eventTimezone = eventTimezone;}

    public String getStartTimezone(){return startTimezone != null ? startTimezone : eventTimezone;}
    public void setStartTimezone(String startTimezone){this.startTimezone = startTimezone;}

    public String getEndTimezone(){return endTimezone != null ? endTimezone : eventTimezone;}
    public void setEndTimezone(String endTimezone){this.endTimezone = endTimezone;}

    public boolean getIsTodo(){return isTodo;}
    public void setIsTodo(boolean isTodo) { this.isTodo = isTodo; }
    public Boolean getSetDue(){return setDue;}
    public void setSetDue(Boolean setDue){this.setDue=setDue;}

    public Long getLinkedTodoId() { return linkedTodoId; }
    public void setLinkedTodoId(Long linkedTodoId) { this.linkedTodoId = linkedTodoId; }

    public boolean getIsComplete() { return isComplete; }
    public void setIsComplete(boolean isComplete) { this.isComplete = isComplete; }

    public boolean getIsNotificationEnabled() { return isNotificationEnabled; }
    public void setIsNotificationEnabled(boolean isNotificationEnabled) { this.isNotificationEnabled = isNotificationEnabled; }

    public Integer getNotificationMinutesBefore() { return notificationMinutesBefore != null ? notificationMinutesBefore : 15; }
    public void setNotificationMinutesBefore(Integer notificationMinutesBefore) { this.notificationMinutesBefore = notificationMinutesBefore != null ? notificationMinutesBefore : 15; }

    public List<Integer> getNotificationTimes() {
        return notificationTimes == null || notificationTimes.isEmpty()
                ? List.of(getNotificationMinutesBefore())
                : new ArrayList<>(notificationTimes);
    }

    public void setNotificationTimes(List<Integer> notificationTimes) {
        this.notificationTimes = notificationTimes == null
                ? new ArrayList<>()
                : new ArrayList<>(notificationTimes);
    }

    public LocalDateTime getNotifiedAt() { return notifiedAt; }
    public void setNotifiedAt(LocalDateTime notifiedAt) { this.notifiedAt = notifiedAt; }
}
