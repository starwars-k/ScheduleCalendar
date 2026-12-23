package com.keito.calendar_backend;

import jakarta.servlet.http.HttpServletRequest;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import javax.sql.DataSource;
import java.sql.Connection;
import java.sql.Statement;
import java.util.Map;

@RestController
public class HealthController {
    private static final Logger logger = LoggerFactory.getLogger(HealthController.class);
    private final DataSource dataSource;

    public HealthController() {
        this(null);
    }

    @Autowired(required = false)
    public HealthController(DataSource dataSource) {
        this.dataSource = dataSource;
    }

    @GetMapping("/api/health")
    public ResponseEntity<String> health() {
        return ResponseEntity.ok("OK");
    }

    @GetMapping("/api/db-status")
    public ResponseEntity<?> dbStatus(HttpServletRequest request) {
        if (dataSource == null) {
            return ResponseEntity.status(HttpStatus.SERVICE_UNAVAILABLE)
                    .body(ApiErrorResponse.dbComputeLimit(request.getHeader(HttpHeaders.ACCEPT_LANGUAGE)));
        }
        try (Connection connection = dataSource.getConnection();
             Statement statement = connection.createStatement()) {
            statement.setQueryTimeout(5);
            try (java.sql.ResultSet ignored = statement.executeQuery("SELECT 1")) {
                return ResponseEntity.ok(Map.of("status", "OK"));
            }
        } catch (Exception exception) {
            logger.warn("Database status check failed: {} {}", request.getMethod(), request.getRequestURI());
            return ResponseEntity.status(HttpStatus.SERVICE_UNAVAILABLE)
                    .body(ApiErrorResponse.dbComputeLimit(request.getHeader(HttpHeaders.ACCEPT_LANGUAGE)));
        }
    }
}
