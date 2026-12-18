package com.keito.calendar_backend;

public record ApiErrorResponse(String code, String error) {
    public static ApiErrorResponse forStatus(int status, String acceptLanguage) {
        boolean japanese = isJapanese(acceptLanguage);
        String code;
        String english;
        String japaneseMessage;
        switch (status) {
            case 400 -> {
                code = "VALIDATION_ERROR";
                english = "Invalid request. Please check the submitted information.";
                japaneseMessage = "入力内容を確認してください。";
            }
            case 401 -> {
                code = "UNAUTHORIZED";
                english = "Authentication is required.";
                japaneseMessage = "認証が必要です。";
            }
            case 403 -> {
                code = "FORBIDDEN";
                english = "You do not have permission to perform this action.";
                japaneseMessage = "この操作を行う権限がありません。";
            }
            case 404 -> {
                code = "NOT_FOUND";
                english = "The requested resource was not found.";
                japaneseMessage = "指定された情報が見つかりません。";
            }
            case 409 -> {
                code = "CONFLICT";
                english = "The request conflicts with the current state.";
                japaneseMessage = "現在の状態とリクエストが競合しています。";
            }
            case 429 -> {
                code = "RATE_LIMITED";
                english = "Too many requests. Please try again later.";
                japaneseMessage = "リクエストが多すぎます。しばらくしてから再試行してください。";
            }
            case 405 -> {
                code = "METHOD_NOT_ALLOWED";
                english = "This request method is not supported.";
                japaneseMessage = "このリクエスト方法はサポートされていません。";
            }
            case 406 -> {
                code = "NOT_ACCEPTABLE";
                english = "The requested response format is not supported.";
                japaneseMessage = "要求されたレスポンス形式はサポートされていません。";
            }
            case 415 -> {
                code = "UNSUPPORTED_MEDIA_TYPE";
                english = "The request content type is not supported.";
                japaneseMessage = "リクエストのコンテンツ形式はサポートされていません。";
            }
            case 502, 503, 504 -> {
                code = "SERVICE_UNAVAILABLE";
                english = "The service is temporarily unavailable. Please try again later.";
                japaneseMessage = "サービスを一時的に利用できません。しばらくしてから再試行してください。";
            }
            default -> {
                code = "INTERNAL_ERROR";
                english = "An unexpected error occurred.";
                japaneseMessage = "予期しないエラーが発生しました。";
            }
        }
        return new ApiErrorResponse(code, japanese ? japaneseMessage : english);
    }

    private static boolean isJapanese(String acceptLanguage) {
        return acceptLanguage != null
                && acceptLanguage.toLowerCase(java.util.Locale.ROOT).startsWith("ja");
    }

    public static ApiErrorResponse invalidCredentials(String acceptLanguage) {
        return new ApiErrorResponse(
                "INVALID_CREDENTIALS",
                isJapanese(acceptLanguage)
                        ? "ユーザー名（またはメールアドレス）かパスワードが正しくありません。"
                        : "Username/email or password is wrong.");
    }
}
