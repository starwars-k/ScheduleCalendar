package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;

class ControllerInputValidationTest {
    @Test
    void rejectsOverlongJobTitleBeforePersistence() {
        User user = authenticatedUser();
        AuthService authService = authenticatedAuthService(user);
        UserRepository userRepository = mock(UserRepository.class);
        when(userRepository.findById(1L)).thenReturn(Optional.of(user));
        JobRepository jobRepository = mock(JobRepository.class);
        JobController controller = new JobController(
                jobRepository,
                mock(EventRepository.class),
                mock(BonusPayRepository.class),
                userRepository,
                authService);
        Job request = new Job();
        request.setTitle("j".repeat(TextInputRules.JOB_TITLE_MAX + 1));
        request.setSalaryType("HOURLY");
        request.setSalaryAmount(BigDecimal.ONE);

        var response = controller.createJob("Bearer token", request);

        assertEquals(HttpStatus.BAD_REQUEST, response.getStatusCode());
        verify(jobRepository, never()).save(any(Job.class));
    }

    @Test
    void rejectsJobTaxRatesAboveOneHundredPercent() {
        User user = authenticatedUser();
        AuthService authService = authenticatedAuthService(user);
        UserRepository userRepository = mock(UserRepository.class);
        when(userRepository.findById(1L)).thenReturn(Optional.of(user));
        JobRepository jobRepository = mock(JobRepository.class);
        JobController controller = new JobController(
                jobRepository,
                mock(EventRepository.class),
                mock(BonusPayRepository.class),
                userRepository,
                authService);
        Job request = new Job();
        request.setTitle("Job");
        request.setSalaryType("HOURLY");
        request.setSalaryAmount(BigDecimal.ONE);
        request.setTaxRatePercent(BigDecimal.valueOf(100.01));

        var response = controller.createJob("Bearer token", request);

        assertEquals(HttpStatus.BAD_REQUEST, response.getStatusCode());
        verify(jobRepository, never()).save(any(Job.class));
    }

    @Test
    void rejectsOverlongBonusNotesBeforePersistence() {
        User user = authenticatedUser();
        AuthService authService = authenticatedAuthService(user);
        UserRepository userRepository = mock(UserRepository.class);
        when(userRepository.findById(1L)).thenReturn(Optional.of(user));
        BonusPayRepository bonusRepository = mock(BonusPayRepository.class);
        BonusPayController controller = new BonusPayController(
                bonusRepository,
                mock(JobRepository.class),
                userRepository,
                authService);
        BonusPay request = new BonusPay();
        request.setTitle("Bonus");
        request.setAmount(BigDecimal.ONE);
        request.setBonusDate(LocalDate.now());
        request.setMemo("n".repeat(TextInputRules.BONUS_NOTES_MAX + 1));

        var response = controller.createBonus("Bearer token", request);

        assertEquals(HttpStatus.BAD_REQUEST, response.getStatusCode());
        verify(bonusRepository, never()).save(any(BonusPay.class));
    }

    @Test
    void rejectsOverlongTodoTitleBeforePersistence() {
        User user = authenticatedUser();
        AuthService authService = authenticatedAuthService(user);
        UserRepository userRepository = mock(UserRepository.class);
        when(userRepository.findById(1L)).thenReturn(Optional.of(user));
        TodoRepository todoRepository = mock(TodoRepository.class);
        TodoController controller = new TodoController(
                todoRepository,
                mock(EventRepository.class),
                userRepository,
                authService);
        TodoItem request = new TodoItem();
        request.setTitle("t".repeat(TextInputRules.TODO_TITLE_MAX + 1));

        var response = controller.createTodo("Bearer token", request);

        assertEquals(HttpStatus.BAD_REQUEST, response.getStatusCode());
        verify(todoRepository, never()).save(any(TodoItem.class));
    }

    private User authenticatedUser() {
        User user = new User("validator", "password");
        user.setId(1L);
        return user;
    }

    private AuthService authenticatedAuthService(User user) {
        AuthService authService = mock(AuthService.class);
        when(authService.parseUserIdFromToken("token")).thenReturn(Optional.of(user.getId()));
        return authService;
    }
}
