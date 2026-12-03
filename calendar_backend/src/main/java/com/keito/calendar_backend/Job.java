package com.keito.calendar_backend;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.PrePersist;
import jakarta.persistence.Table;

import java.math.BigDecimal;
import java.time.LocalDateTime;

@Entity
@Table(name = "jobs")
public class Job {
    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "user_id", nullable = false)
    private Long userId;

    @Column(nullable = false)
    private String title;

    private String place;

    @Column(nullable = false)
    private String salaryType;

    @Column(nullable = false, precision = 19, scale = 4)
    private BigDecimal salaryAmount;

    @Column(nullable = false, length = 10, columnDefinition = "varchar(10) default 'NONE'")
    private String transportType = "NONE";

    @Column(name = "transport_amount", nullable = false, precision = 19, scale = 4,
            columnDefinition = "numeric(19,4) default 0")
    private BigDecimal transportAmount = BigDecimal.ZERO;

    @Column(name = "tax_rate_percent", precision = 5, scale = 2)
    private BigDecimal taxRatePercent;

    @Column(nullable = false, updatable = false)
    private LocalDateTime createdAt;

    @PrePersist
    void setCreatedAt() {
        if (createdAt == null) {
            createdAt = LocalDateTime.now();
        }
    }

    public Long getId() { return id; }
    public void setId(Long id) { this.id = id; }
    public Long getUserId() { return userId; }
    public void setUserId(Long userId) { this.userId = userId; }
    public String getTitle() { return title; }
    public void setTitle(String title) { this.title = title; }
    public String getPlace() { return place; }
    public void setPlace(String place) { this.place = place; }
    public String getSalaryType() { return salaryType; }
    public void setSalaryType(String salaryType) { this.salaryType = salaryType; }
    public BigDecimal getSalaryAmount() { return salaryAmount; }
    public void setSalaryAmount(BigDecimal salaryAmount) { this.salaryAmount = salaryAmount; }
    public String getTransportType() { return transportType == null ? "NONE" : transportType; }
    public void setTransportType(String transportType) { this.transportType = transportType; }
    public BigDecimal getTransportAmount() {
        return transportAmount == null ? BigDecimal.ZERO : transportAmount;
    }
    public void setTransportAmount(BigDecimal transportAmount) { this.transportAmount = transportAmount; }
    public BigDecimal getTaxRatePercent() {
        return taxRatePercent;
    }
    public void setTaxRatePercent(BigDecimal taxRatePercent) { this.taxRatePercent = taxRatePercent; }
    public LocalDateTime getCreatedAt() { return createdAt; }
    public void setCreatedAt(LocalDateTime createdAt) { this.createdAt = createdAt; }
}
