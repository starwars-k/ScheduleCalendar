package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertTrue;

import org.junit.jupiter.api.Test;

class UserFeatureDefaultsTest {

    @Test
    void enablesAllFeatureSettingsForNewUsers() {
        User user = new User("new-user", "password");

        assertTrue(user.isEnableTodoList());
        assertTrue(user.isEnablePayroll());
        assertTrue(user.getEnableNotification());
        assertTrue(user.isEnableNotifications());
        assertTrue(user.isShowBirthdayAge());
    }
}
