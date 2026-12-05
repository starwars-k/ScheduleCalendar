package com.keito.calendar_backend;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.Map;
import java.util.Optional;
import java.util.Set;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

class UserDataIsolationTest {

    private UserRepository userRepository;
    private EventRepository eventRepository;
    private TodoRepository todoRepository;
    private JobRepository jobRepository;
    private BonusPayRepository bonusPayRepository;
    private AuthService authService;

    private UserController userController;
    private EventController eventController;
    private TodoController todoController;
    private JobController jobController;
    private BonusPayController bonusPayController;

    private User user1;
    private User user2;
    private final ObjectMapper objectMapper = new ObjectMapper();

    @BeforeEach
    void setUp() {
        userRepository = mock(UserRepository.class);
        eventRepository = mock(EventRepository.class);
        todoRepository = mock(TodoRepository.class);
        jobRepository = mock(JobRepository.class);
        bonusPayRepository = mock(BonusPayRepository.class);
        authService = mock(AuthService.class);

        user1 = new User("user1", "hash1");
        user1.setId(1L);
        user1.setEmail("user1@example.com");

        user2 = new User("user2", "hash2");
        user2.setId(2L);
        user2.setEmail("user2@example.com");

        when(authService.parseUserIdFromToken("token1")).thenReturn(Optional.of(1L));
        when(authService.parseUserIdFromToken("token2")).thenReturn(Optional.of(2L));

        when(userRepository.findById(1L)).thenReturn(Optional.of(user1));
        when(userRepository.findById(2L)).thenReturn(Optional.of(user2));

        userController = new UserController(userRepository, eventRepository, authService);
        eventController = new EventController(eventRepository, userRepository, authService, todoRepository, jobRepository);
        todoController = new TodoController(todoRepository, eventRepository, userRepository, authService);
        jobController = new JobController(jobRepository, eventRepository, bonusPayRepository, userRepository, authService);
        bonusPayController = new BonusPayController(bonusPayRepository, jobRepository, userRepository, authService);
    }

    @Test
    void userSettingsExposesOnlyProfileDataWithoutCredentialsOrDomainRecords() throws Exception {
        ResponseEntity<?> response = userController.getSettings("Bearer token1");
        assertEquals(HttpStatus.OK, response.getStatusCode());
        Map<?, ?> body = assertInstanceOf(Map.class, response.getBody());
        assertEquals(Set.of(
                "username",
                "email",
                "birthday",
                "currency",
                "timezone",
                "language",
                "enableTodoList",
                "enablePayroll",
                "enableNotifications",
                "showBirthdayAge",
                "taxEnabled",
                "taxRatePercent",
                "fixedMonthlyDeduction",
                "payrollTargetAmount",
                "payrollTargetPeriod",
                "monthlyPayrollTarget",
                "yearlyPayrollTarget",
                "setupComplete"), body.keySet());
        assertEquals("user1", body.get("username"));
        assertEquals("user1@example.com", body.get("email"));
        String json = objectMapper.writeValueAsString(body);
        assertDoesNotContainDomainData(json);
    }

    private void assertDoesNotContainDomainData(String json) {
        assertFalse(json.contains("passwordHash"));
        assertFalse(json.contains("hash1"));
        assertFalse(json.contains("DailyEvent"));
        assertFalse(json.contains("TodoItem"));
        assertFalse(json.contains("Job"));
        assertFalse(json.contains("BonusPay"));
        assertFalse(json.contains("\"events\""));
        assertFalse(json.contains("\"todos\""));
        assertFalse(json.contains("\"jobs\""));
        assertFalse(json.contains("\"bonuses\""));
    }

    @Test
    void userCannotAccessOrModifyOtherUsersEvents() {
        DailyEvent user2Event = new DailyEvent("Secret Event", "User 2 Event", LocalDateTime.now(), LocalDateTime.now().plusHours(1), "Personal", false, false);
        user2Event.setId(100L);
        user2Event.setUserId(2L);

        when(eventRepository.findById(100L)).thenReturn(Optional.of(user2Event));

        ResponseEntity<?> updateResponse = eventController.updateEvent("Bearer token1", 100L, user2Event);
        assertEquals(HttpStatus.NOT_FOUND, updateResponse.getStatusCode());

        ResponseEntity<?> deleteResponse = eventController.deleteEvent("Bearer token1", 100L);
        assertEquals(HttpStatus.NOT_FOUND, deleteResponse.getStatusCode());
    }

    @Test
    void userCannotAccessOrModifyOtherUsersTodos() {
        TodoItem user2Todo = new TodoItem();
        user2Todo.setId(200L);
        user2Todo.setUserId(2L);
        user2Todo.setTitle("User 2 Todo");

        when(todoRepository.findByIdAndUserId(200L, 1L)).thenReturn(Optional.empty());
        when(todoRepository.findByIdAndUserId(200L, 2L)).thenReturn(Optional.of(user2Todo));

        ResponseEntity<?> toggleResponse = todoController.toggleComplete("Bearer token1", 200L);
        assertEquals(HttpStatus.NOT_FOUND, toggleResponse.getStatusCode());

        ResponseEntity<?> deleteResponse = todoController.deleteTodo("Bearer token1", 200L);
        assertEquals(HttpStatus.NOT_FOUND, deleteResponse.getStatusCode());
    }

    @Test
    void userCannotAccessOrModifyOtherUsersJobsAndBonuses() {
        Job user2Job = new Job();
        user2Job.setId(300L);
        user2Job.setUserId(2L);

        when(jobRepository.findByIdAndUserId(300L, 1L)).thenReturn(Optional.empty());
        ResponseEntity<?> deleteJobResponse = jobController.deleteJob("Bearer token1", 300L);
        assertEquals(HttpStatus.NOT_FOUND, deleteJobResponse.getStatusCode());

        BonusPay user2Bonus = new BonusPay();
        user2Bonus.setId(400L);
        user2Bonus.setUserId(2L);

        when(bonusPayRepository.findByIdAndUserId(400L, 1L)).thenReturn(Optional.empty());
        ResponseEntity<?> deleteBonusResponse = bonusPayController.deleteBonus("Bearer token1", 400L);
        assertEquals(HttpStatus.NOT_FOUND, deleteBonusResponse.getStatusCode());
    }
}
