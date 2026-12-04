package com.keito.calendar_backend;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.PrePersist;
import jakarta.persistence.Table;
import java.time.LocalDateTime;

@Entity
@Table(name = "user_inquiries")
public class UserInquiry {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(nullable = false)
    private String subject;

    @Column(nullable = false, columnDefinition = "text")
    private String details;

    @Column(nullable = false, length = 50)
    private String category;

    @Column(name = "triage_label", nullable = false, length = 50)
    private String triageLabel;

    @Column(name = "triage_reason", nullable = false, columnDefinition = "text")
    private String triageReason;

    @Column(name = "github_issue_number")
    private Integer githubIssueNumber;

    @Column(nullable = false, length = 10, columnDefinition = "varchar(10) default 'OPEN'")
    private String status = "OPEN";

    @Column(name = "manual_status", nullable = false, length = 20,
            columnDefinition = "varchar(20) default 'AUTO_PENDING'")
    private String manualStatus = "AUTO_PENDING";

    @Column(name = "created_at", nullable = false, updatable = false,
            columnDefinition = "timestamp default CURRENT_TIMESTAMP")
    private LocalDateTime createdAt;

    @PrePersist
    protected void onCreate() {
        if (createdAt == null) {
            createdAt = LocalDateTime.now();
        }
    }

    public Long getId() { return id; }
    public void setId(Long id) { this.id = id; }
    public String getSubject() { return subject; }
    public void setSubject(String subject) { this.subject = subject; }
    public String getDetails() { return details; }
    public void setDetails(String details) { this.details = details; }
    public String getCategory() { return category; }
    public void setCategory(String category) { this.category = category; }
    public String getTriageLabel() { return triageLabel; }
    public void setTriageLabel(String triageLabel) { this.triageLabel = triageLabel; }
    public String getTriageReason() { return triageReason; }
    public void setTriageReason(String triageReason) { this.triageReason = triageReason; }
    public Integer getGithubIssueNumber() { return githubIssueNumber; }
    public void setGithubIssueNumber(Integer githubIssueNumber) { this.githubIssueNumber = githubIssueNumber; }
    public String getStatus() { return status; }
    public void setStatus(String status) { this.status = status; }
    public String getManualStatus() { return manualStatus; }
    public void setManualStatus(String manualStatus) { this.manualStatus = manualStatus; }
    public LocalDateTime getCreatedAt() { return createdAt; }
    public void setCreatedAt(LocalDateTime createdAt) { this.createdAt = createdAt; }
}
