package com.keito.calendar_backend;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.math.BigDecimal;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;

@RestController
@RequestMapping("/api/jobs")
public class JobController {
    private static final Set<String> SALARY_TYPES = Set.of("YEARLY", "MONTHLY", "DAILY", "HOURLY");
    private static final Set<String> TRANSPORT_TYPES = Set.of("NONE", "PER_SHIFT", "MONTHLY");

    private final JobRepository jobRepository;
    private final EventRepository eventRepository;
    private final BonusPayRepository bonusPayRepository;
    private final UserRepository userRepository;
    private final AuthService authService;
    private final SecurityAlertService securityAlertService;
    @org.springframework.beans.factory.annotation.Autowired(required = false)
    private WebPushService webPushService;

    private void notifyPushCacheDirty() {
        if (webPushService != null) webPushService.markDirty();
    }

    public JobController(
            JobRepository jobRepository,
            EventRepository eventRepository,
            BonusPayRepository bonusPayRepository,
            UserRepository userRepository,
            AuthService authService
    ) {
        this(jobRepository, eventRepository, bonusPayRepository, userRepository, authService, null);
    }

    @org.springframework.beans.factory.annotation.Autowired
    public JobController(
            JobRepository jobRepository,
            EventRepository eventRepository,
            BonusPayRepository bonusPayRepository,
            UserRepository userRepository,
            AuthService authService,
            @org.springframework.beans.factory.annotation.Autowired(required = false)
            SecurityAlertService securityAlertService
    ) {
        this.jobRepository = jobRepository;
        this.eventRepository = eventRepository;
        this.bonusPayRepository = bonusPayRepository;
        this.userRepository = userRepository;
        this.authService = authService;
        this.securityAlertService = securityAlertService;
    }

    private Optional<User> getAuthenticatedUser(String authHeader) {
        if (authHeader == null || !authHeader.startsWith("Bearer ")) {
            return Optional.empty();
        }
        return authService.parseUserIdFromToken(authHeader.substring(7))
                .flatMap(userRepository::findById);
    }

    private String validate(Job request) {
        if (request.getTitle() == null || request.getTitle().isBlank()) {
            return "Title is required";
        }
        if (TextInputRules.length(request.getTitle()) > TextInputRules.JOB_TITLE_MAX) {
            return "Title is too long";
        }
        if (TextInputRules.length(request.getPlace()) > TextInputRules.JOB_PLACE_MAX) {
            return "Place is too long";
        }
        if (request.getSalaryType() == null
                || !SALARY_TYPES.contains(request.getSalaryType().trim().toUpperCase())) {
            return "Salary type must be YEARLY, MONTHLY, DAILY, or HOURLY";
        }
        BigDecimal amount = request.getSalaryAmount();
        if (amount == null || amount.signum() < 0) {
            return "Salary amount must be zero or greater";
        }
        String transportType = request.getTransportType();
        if (transportType != null
                && !TRANSPORT_TYPES.contains(transportType.trim().toUpperCase())) {
            return "Transport type must be NONE, PER_SHIFT, or MONTHLY";
        }
        BigDecimal transportAmount = request.getTransportAmount();
        if (transportAmount != null && transportAmount.signum() < 0) {
            return "Transport amount must be zero or greater";
        }
        BigDecimal taxRatePercent = request.getTaxRatePercent();
        if (taxRatePercent != null
                && (taxRatePercent.signum() < 0
                || taxRatePercent.compareTo(BigDecimal.valueOf(100)) > 0)) {
            return "Tax rate must be a number from 0 to 100";
        }
        return null;
    }

    private void sanitizeText(Job request) {
        request.setTitle(TextInputRules.sanitize(request.getTitle()));
        request.setPlace(TextInputRules.sanitize(request.getPlace()));
    }

    @GetMapping
    @Transactional(readOnly = true)
    public ResponseEntity<?> getJobs(
            @RequestHeader(value = "Authorization", required = false) String authHeader
    ) {
        Optional<User> user = getAuthenticatedUser(authHeader);
        if (user.isEmpty()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }
        List<Job> jobs = jobRepository.findByUserIdOrderByCreatedAtDesc(user.get().getId());
        return ResponseEntity.ok(jobs);
    }

    @PostMapping
    @Transactional
    public ResponseEntity<?> createJob(
            @RequestHeader(value = "Authorization", required = false) String authHeader,
            @RequestBody Job request
    ) {
        Optional<User> user = getAuthenticatedUser(authHeader);
        if (user.isEmpty()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }
        sanitizeText(request);
        String validationError = validate(request);
        if (validationError != null) {
            return ResponseEntity.badRequest().body(Map.of("error", validationError));
        }

        Job job = new Job();
        job.setUserId(user.get().getId());
        copyEditableFields(request, job);
        return ResponseEntity.status(HttpStatus.CREATED).body(jobRepository.save(job));
    }

    @PutMapping("/{id}")
    @Transactional
    public ResponseEntity<?> updateJob(
            @RequestHeader(value = "Authorization", required = false) String authHeader,
            @PathVariable Long id,
            @RequestBody Job request
    ) {
        Optional<User> user = getAuthenticatedUser(authHeader);
        if (user.isEmpty()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }
        Optional<Job> existing = jobRepository.findByIdAndUserId(id, user.get().getId());
        if (existing.isEmpty()) {
            if (securityAlertService != null && jobRepository.existsById(id)) {
                securityAlertService.recordCrossUserAccess(
                        "job", id, user.get().getId(), "PUT", "/api/jobs/" + id);
            }
            return ResponseEntity.status(HttpStatus.NOT_FOUND).body(Map.of("error", "Job not found"));
        }
        sanitizeText(request);
        String validationError = validate(request);
        if (validationError != null) {
            return ResponseEntity.badRequest().body(Map.of("error", validationError));
        }

        Job job = existing.get();
        copyEditableFields(request, job);
        return ResponseEntity.ok(jobRepository.save(job));
    }

    @DeleteMapping("/{id}")
    @Transactional
    public ResponseEntity<?> deleteJob(
            @RequestHeader(value = "Authorization", required = false) String authHeader,
            @PathVariable Long id
    ) {
        Optional<User> user = getAuthenticatedUser(authHeader);
        if (user.isEmpty()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }
        Optional<Job> existing = jobRepository.findByIdAndUserId(id, user.get().getId());
        if (existing.isEmpty()) {
            if (securityAlertService != null && jobRepository.existsById(id)) {
                securityAlertService.recordCrossUserAccess(
                        "job", id, user.get().getId(), "DELETE", "/api/jobs/" + id);
            }
            return ResponseEntity.status(HttpStatus.NOT_FOUND).body(Map.of("error", "Job not found"));
        }

        eventRepository.findByJobIdAndUserId(id, user.get().getId()).forEach(event -> {
            event.setJobId(null);
            eventRepository.save(event);
            notifyPushCacheDirty();
        });
        bonusPayRepository.findByJobIdAndUserId(id, user.get().getId()).forEach(bonus -> {
            bonus.setJobId(null);
            bonusPayRepository.save(bonus);
        });
        jobRepository.delete(existing.get());
        return ResponseEntity.noContent().build();
    }

    private void copyEditableFields(Job source, Job target) {
        target.setTitle(source.getTitle());
        target.setPlace(source.getPlace() == null ? "" : source.getPlace());
        target.setSalaryType(source.getSalaryType().trim().toUpperCase());
        target.setSalaryAmount(source.getSalaryAmount());
        target.setTransportType(source.getTransportType() == null
                ? "NONE"
                : source.getTransportType().trim().toUpperCase());
        target.setTransportAmount(source.getTransportAmount());
        target.setTaxRatePercent(source.getTaxRatePercent());
    }
}
