package com.keito.calendar_backend;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.math.BigDecimal;
import java.util.List;
import java.util.Map;
import java.util.Optional;

@RestController
@RequestMapping("/api/bonuses")
public class BonusPayController {
    private final BonusPayRepository bonusPayRepository;
    private final JobRepository jobRepository;
    private final UserRepository userRepository;
    private final AuthService authService;
    private final SecurityAlertService securityAlertService;

    public BonusPayController(
            BonusPayRepository bonusPayRepository,
            JobRepository jobRepository,
            UserRepository userRepository,
            AuthService authService
    ) {
        this(bonusPayRepository, jobRepository, userRepository, authService, null);
    }

    @org.springframework.beans.factory.annotation.Autowired
    public BonusPayController(
            BonusPayRepository bonusPayRepository,
            JobRepository jobRepository,
            UserRepository userRepository,
            AuthService authService,
            @org.springframework.beans.factory.annotation.Autowired(required = false)
            SecurityAlertService securityAlertService
    ) {
        this.bonusPayRepository = bonusPayRepository;
        this.jobRepository = jobRepository;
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

    private String validate(BonusPay request, Long userId) {
        if (TextInputRules.length(request.getTitle()) > TextInputRules.BONUS_TITLE_MAX) {
            return "Title is too long";
        }
        if (TextInputRules.length(request.getMemo()) > TextInputRules.BONUS_NOTES_MAX) {
            return "Notes are too long";
        }
        if (request.getAmount() == null || request.getAmount().signum() < 0) {
            return "Amount must be zero or greater";
        }
        if (request.getBonusDate() == null) {
            return "Bonus date is required";
        }
        if (request.getJobId() != null
                && jobRepository.findByIdAndUserId(request.getJobId(), userId).isEmpty()) {
            return "Job not found";
        }
        return null;
    }

    private void sanitizeText(BonusPay request) {
        request.setTitle(TextInputRules.sanitize(request.getTitle()));
        request.setMemo(TextInputRules.sanitize(request.getMemo()));
    }

    @GetMapping
    @Transactional(readOnly = true)
    public ResponseEntity<?> getBonuses(
            @RequestHeader(value = "Authorization", required = false) String authHeader
    ) {
        Optional<User> user = getAuthenticatedUser(authHeader);
        if (user.isEmpty()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }
        List<BonusPay> bonuses = bonusPayRepository.findByUserIdOrderByBonusDateDesc(user.get().getId());
        return ResponseEntity.ok(bonuses);
    }

    @PostMapping
    @Transactional
    public ResponseEntity<?> createBonus(
            @RequestHeader(value = "Authorization", required = false) String authHeader,
            @RequestBody BonusPay request
    ) {
        Optional<User> user = getAuthenticatedUser(authHeader);
        if (user.isEmpty()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }
        sanitizeText(request);
        String validationError = validate(request, user.get().getId());
        if (validationError != null) {
            if ("Job not found".equals(validationError) && securityAlertService != null
                    && request.getJobId() != null && jobRepository.existsById(request.getJobId())) {
                securityAlertService.recordCrossUserAccess(
                        "job", request.getJobId(), user.get().getId(), "POST", "/api/bonuses");
            }
            return ResponseEntity.badRequest().body(Map.of("error", validationError));
        }

        BonusPay bonus = new BonusPay();
        bonus.setUserId(user.get().getId());
        copyFields(request, bonus, user.get());
        return ResponseEntity.status(HttpStatus.CREATED).body(bonusPayRepository.save(bonus));
    }

    @PutMapping("/{id}")
    @Transactional
    public ResponseEntity<?> updateBonus(
            @RequestHeader(value = "Authorization", required = false) String authHeader,
            @PathVariable Long id,
            @RequestBody BonusPay request
    ) {
        Optional<User> user = getAuthenticatedUser(authHeader);
        if (user.isEmpty()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }
        Optional<BonusPay> existing = bonusPayRepository.findByIdAndUserId(id, user.get().getId());
        if (existing.isEmpty()) {
            if (securityAlertService != null && bonusPayRepository.existsById(id)) {
                securityAlertService.recordCrossUserAccess(
                        "bonus", id, user.get().getId(), "PUT", "/api/bonuses/" + id);
            }
            return ResponseEntity.status(HttpStatus.NOT_FOUND).body(Map.of("error", "Bonus not found"));
        }
        sanitizeText(request);
        String validationError = validate(request, user.get().getId());
        if (validationError != null) {
            if ("Job not found".equals(validationError) && securityAlertService != null
                    && request.getJobId() != null && jobRepository.existsById(request.getJobId())) {
                securityAlertService.recordCrossUserAccess(
                        "job", request.getJobId(), user.get().getId(), "PUT", "/api/bonuses/" + id);
            }
            return ResponseEntity.badRequest().body(Map.of("error", validationError));
        }

        BonusPay bonus = existing.get();
        copyFields(request, bonus, user.get());
        return ResponseEntity.ok(bonusPayRepository.save(bonus));
    }

    @DeleteMapping("/{id}")
    @Transactional
    public ResponseEntity<?> deleteBonus(
            @RequestHeader(value = "Authorization", required = false) String authHeader,
            @PathVariable Long id
    ) {
        Optional<User> user = getAuthenticatedUser(authHeader);
        if (user.isEmpty()) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of("error", "Unauthorized"));
        }
        Optional<BonusPay> existing = bonusPayRepository.findByIdAndUserId(id, user.get().getId());
        if (existing.isEmpty()) {
            if (securityAlertService != null && bonusPayRepository.existsById(id)) {
                securityAlertService.recordCrossUserAccess(
                        "bonus", id, user.get().getId(), "DELETE", "/api/bonuses/" + id);
            }
            return ResponseEntity.status(HttpStatus.NOT_FOUND).body(Map.of("error", "Bonus not found"));
        }
        bonusPayRepository.delete(existing.get());
        return ResponseEntity.noContent().build();
    }

    private void copyFields(BonusPay source, BonusPay target, User user) {
        BigDecimal amount = source.getAmount();
        target.setTitle(source.getTitle() == null || source.getTitle().isBlank()
                ? ("ja".equalsIgnoreCase(user.getLanguage()) ? "ボーナス給与" : "Bonus")
                : source.getTitle());
        target.setAmount(amount);
        target.setBonusDate(source.getBonusDate());
        target.setJobId(source.getJobId());
        target.setMemo(source.getMemo() == null ? "" : source.getMemo());
    }
}
