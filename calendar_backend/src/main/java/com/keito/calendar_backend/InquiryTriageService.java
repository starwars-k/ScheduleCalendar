package com.keito.calendar_backend;

import java.util.List;
import java.util.Locale;
import org.springframework.stereotype.Service;

@Service
public class InquiryTriageService {
    private static final List<String> PERSONAL_ACCOUNT_KEYWORDS = List.of(
            "password", "forgot password", "login issue", "delete my account",
            "パスワード", "ログインできない", "アカウント削除", "退会");
    private static final List<String> PRODUCT_AREAS = List.of(
            "calendar", "event", "schedule", "recurring", "repeat", "holiday", "timezone",
            "notification", "reminder", "year view", "month view", "todo", "to-do", "task",
            "checklist", "payroll", "job", "shift", "salary", "bonus", "tax", "settings",
            "カレンダー", "予定", "スケジュール", "繰り返し", "祝日", "タイムゾーン", "通知",
            "タスク", "やること", "期限", "給与", "シフト", "設定");
    private static final List<String> CLEAR_BUG_KEYWORDS = List.of(
            "bug", "fix", "broken", "not working", "doesn't work", "error", "incorrect",
            "wrong", "fails", "crash", "不具合", "動かない", "表示されない", "間違い");
    private static final List<String> PERFORMANCE_KEYWORDS = List.of(
            "slow", "too slow", "slowness", "performance", "lag", "takes too long", "遅い");
    private static final List<String> MINOR_UI_KEYWORDS = List.of(
            "ui", "layout", "button", "spacing", "alignment", "color", "colour", "font",
            "visual", "display", "contrast", "padding", "margin", "too small", "too large",
            "配置", "色", "見づらい", "レイアウト");
    private static final List<String> HIGH_RISK_KEYWORDS = List.of(
            "database schema", "db schema", "schema change", "schema migration", "database migration",
            "alter table", "authentication", "authorization", "oauth", "security", "login",
            "sign in", "billing", "payment", "checkout", "refund", "subscription", "invoice",
            "請求", "決済", "支払い", "認証", "セキュリティ");

    private final TriageSettingsService settingsService;

    public InquiryTriageService(TriageSettingsService settingsService) {
        this.settingsService = settingsService;
    }

    public Decision evaluate(InquiryRequest request) {
        if (request == null) return needsApproval("Inquiry details are required.");

        TriageSettings settings = settingsService.getCurrent();
        if (!settings.isAutoUpdateEnabled()) {
            return needsApproval("Automatic updates are disabled by the owner.");
        }

        String category = request.category() == null
                ? ""
                : request.category().trim().toUpperCase(Locale.ROOT);
        String title = request.title() == null ? "" : request.title().trim();
        String description = request.description() == null ? "" : request.description().trim();
        String content = (title + " " + description).toLowerCase(Locale.ROOT);

        if (containsAny(content, HIGH_RISK_KEYWORDS)) {
            return needsApproval(
                    "Database schema, authentication/security, and billing/payment changes require owner approval.");
        }
        if (containsAny(content, PERSONAL_ACCOUNT_KEYWORDS)) {
            return needsApproval("Personal account support requests require owner approval.");
        }

        boolean hasProductArea = containsAny(content, PRODUCT_AREAS);
        boolean clearBug = ("BUG".equals(category) || "CALENDAR".equals(category))
                && hasProductArea
                && containsAny(content, CLEAR_BUG_KEYWORDS);
        boolean targetedPerformance = hasProductArea
                && containsAny(content, PERFORMANCE_KEYWORDS);
        boolean minorUiImprovement = ("UI".equals(category) || containsAny(content, MINOR_UI_KEYWORDS))
                && containsAny(content, MINOR_UI_KEYWORDS)
                && containsAny(content, List.of("improve", "improvement", "fix", "too small", "too large",
                        "改善", "配置", "見づらい"));

        if (clearBug || targetedPerformance || minorUiImprovement) {
            return new Decision(true, "BUILT_IN_RULES", "The inquiry matches a built-in low-risk triage rule.");
        }
        return needsApproval("The intended change is ambiguous or outside the built-in low-risk triage rules.");
    }

    private static boolean containsAny(String content, List<String> keywords) {
        return keywords.stream().anyMatch(content::contains);
    }

    private static Decision needsApproval(String reason) {
        return new Decision(false, "NEEDS_APPROVAL", reason);
    }

    public record Decision(boolean eligible, String ruleCategory, String reason) {}
}
