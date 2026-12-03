package com.keito.calendar_backend;

import jakarta.persistence.Column;
import jakarta.persistence.Embeddable;

@Embeddable
public class DailyEventAllowance {
    @Column(name = "allowance_name", nullable = false)
    private String name;

    @Column(name = "allowance_amount", nullable = false)
    private Double amount;

    public DailyEventAllowance() {}

    public DailyEventAllowance(String name, Double amount) {
        this.name = name;
        this.amount = amount;
    }

    public String getName() { return name; }
    public void setName(String name) { this.name = name; }

    public Double getAmount() { return amount; }
    public void setAmount(Double amount) { this.amount = amount; }
}
