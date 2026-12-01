package com.keito.calendar_backend;

import static org.junit.jupiter.api.Assertions.assertEquals;

import org.junit.jupiter.api.Test;

class TextInputRulesTest {
    @Test
    void sanitizesControlCharactersAndCountsUnicodeCodePoints() {
        assertEquals("Event\nnotes", TextInputRules.sanitize("  Event\u0000\nnotes  "));
        assertEquals(2, TextInputRules.length("😀😀"));
    }
}
