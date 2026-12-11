package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assertions.assertNull;

import com.fasterxml.jackson.databind.ObjectMapper;
import java.lang.reflect.Constructor;
import java.lang.reflect.Field;
import java.util.Set;
import org.junit.jupiter.api.Test;

class UserFeatureDefaultsTest {
    private final ObjectMapper objectMapper = new ObjectMapper();
    private static final Set<String> NON_USER_TYPES = Set.of(
            DailyEvent.class.getName(),
            TodoItem.class.getName(),
            Job.class.getName(),
            BonusPay.class.getName());

    @Test
    void enablesAllFeatureSettingsForNewUsers() {
        User user = new User("new-user", "password");

        assertTrue(user.isEnableTodoList());
        assertTrue(user.isEnablePayroll());
        assertTrue(user.getEnableNotification());
        assertTrue(user.isEnableNotifications());
        assertTrue(user.isShowBirthdayAge());
        assertTrue(user.getPayrollTargetPeriod().equals("MONTHLY"));
        assertNull(user.getSeasonalEventCountries());
        user.setSeasonalEventCountries("");
        assertTrue(user.getSeasonalEventCountries().isEmpty());
    }

    @Test
    void userEntityJsonOmitsCredentialHashAndDomainRecords() throws Exception {
        User user = new User("private-user", "sensitive-hash");

        String json = objectMapper.writeValueAsString(user);

        assertFalse(json.contains("sensitive-hash"));
        assertFalse(json.contains("passwordHash"));
        assertFalse(json.contains("DailyEvent"));
        assertFalse(json.contains("TodoItem"));
        assertFalse(json.contains("Job"));
        assertFalse(json.contains("BonusPay"));
    }

    @Test
    void userFieldsAndConstructorsDoNotReferenceNonUserDomainRecords() {
        for (Field field : User.class.getDeclaredFields()) {
            assertNotDomainType(field.getType().getName(), field.getName());
            assertNotDomainType(field.getGenericType().getTypeName(), field.getName());
        }

        for (Constructor<?> constructor : User.class.getDeclaredConstructors()) {
            for (Class<?> parameterType : constructor.getParameterTypes()) {
                assertNotDomainType(parameterType.getName(), constructor.toString());
            }
        }
    }

    private void assertNotDomainType(String typeName, String member) {
        for (String domainType : NON_USER_TYPES) {
            assertFalse(typeName.contains(domainType), member + " references " + domainType);
        }
    }
}
