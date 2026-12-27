package com.keito.calendar_backend;

public final class TextInputRules {
    public static final int EVENT_TITLE_MAX = 200;
    public static final int EVENT_NOTES_MAX = 4000;
    public static final int JOB_TITLE_MAX = 120;
    public static final int JOB_PLACE_MAX = 200;
    public static final int BONUS_TITLE_MAX = 120;
    public static final int BONUS_NOTES_MAX = 4000;
    public static final int TODO_TITLE_MAX = 200;
    public static final int EVENT_TYPE_NAME_MAX = 32;
    public static final int INQUIRY_CATEGORY_MAX = 32;
    public static final int INQUIRY_TITLE_MAX = 200;
    public static final int INQUIRY_DETAILS_MAX = 10000;

    private TextInputRules() {}

    public static String sanitize(String value) {
        if (value == null) {
            return null;
        }
        StringBuilder sanitized = new StringBuilder(value.length());
        value.codePoints()
                .filter(codePoint -> !Character.isISOControl(codePoint)
                        || codePoint == '\n'
                        || codePoint == '\r'
                        || codePoint == '\t')
                .forEach(sanitized::appendCodePoint);
        return sanitized.toString().strip();
    }

    public static int length(String value) {
        return value == null ? 0 : value.codePointCount(0, value.length());
    }
}
