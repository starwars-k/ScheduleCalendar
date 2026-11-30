import 'dart:convert';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calendar_frontend/initialSetupPage.dart';
import 'package:calendar_frontend/notification_service.dart';

class SettingsPage extends StatefulWidget {
  final String backendBaseUrl;
  final String authToken;
  final String username;
  final UserAppSettings initialSettings;
  final void Function(UserAppSettings updated) onSettingsUpdated;
  final VoidCallback onLogout;

  const SettingsPage({
    super.key,
    required this.backendBaseUrl,
    required this.authToken,
    required this.username,
    required this.initialSettings,
    required this.onSettingsUpdated,
    required this.onLogout,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late String _timezone;
  late String _language;
  late String _currency;
  late bool _enableTodoList;
  late bool _enablePayroll;
  late bool _enableNotification;
  late bool _showBirthdayAge;
  late String _savedUsername;
  late String _savedEmail;
  DateTime? _birthday;

  static const Color appleRed = Color(0xFFFF3B30);
  static const Color appleGroupedBg = Color(0xFFF2F2F7);
  static const Color appleHairline = Color(0xFFE5E5EA);
  static const Color appleSecondaryLabel = Color(0xFF8E8E93);
  static const List<String> _personalAccountInquiryKeywords = [
    'password',
    'forgot password',
    'login issue',
    'delete my account',
    'パスワード',
    'ログインできない',
    'アカウント削除',
    '退会',
  ];
  static const Map<String, List<String>> _inquiryDomainKeywords = {
    'Calendar': [
      'calendar',
      'event',
      'schedule',
      'recurring',
      'repeat',
      'holiday',
      'timezone',
      'notification',
      'reminder',
      'year view',
      'month view',
      'カレンダー',
      '予定',
      'スケジュール',
      '繰り返し',
      '祝日',
      'タイムゾーン',
      '通知',
      '年表示',
      '月表示',
    ],
    'To-Do List': [
      'todo',
      'to-do',
      'task',
      'checklist',
      'priority',
      'due date',
      'タスク',
      'やること',
      '期限',
      '優先度',
    ],
    'Payroll': [
      'payroll',
      'job',
      'shift',
      'salary',
      'wage',
      'hourly',
      'daily',
      'monthly',
      'yearly',
      'bonus',
      'tax',
      'withholding',
      'transport',
      'allowance',
      'break',
      'deduction',
      '給料',
      '給与',
      'シフト',
      '時給',
      '日給',
      '月給',
      '年収',
      'ボーナス',
      '税金',
      '源泉徴収',
      '手取り',
      '交通費',
      '手当',
      '賄い',
      '休憩',
      '天引き',
    ],
  };

  bool get _isJa => _language == 'ja';

  @override
  void initState() {
    super.initState();
    _timezone = widget.initialSettings.timezone;
    _language = widget.initialSettings.language;
    _currency = widget.initialSettings.currency == 'JPY' ? 'JPY' : 'USD';
    _enableTodoList = widget.initialSettings.enableTodoList;
    _enablePayroll = widget.initialSettings.enablePayroll;
    _enableNotification = widget.initialSettings.enableNotifications;
    _showBirthdayAge = widget.initialSettings.showBirthdayAge;
    _savedUsername = widget.username;
    _savedEmail = widget.initialSettings.email;
    if (widget.initialSettings.birthday.isNotEmpty) {
      _birthday = DateTime.tryParse(widget.initialSettings.birthday);
    }
  }

  String _formatBirthday(DateTime? dt) {
    if (dt == null) return _isJa ? '未設定' : 'Not set';
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _extractFriendlyError(http.Response response, String fallback) {
    if (response.statusCode == 404) {
      return _isJa
          ? 'APIが見つかりません (404)。ローカルでテストする場合は --dart-define=BACKEND_BASE_URL=http://localhost:8080 を指定するか、mainへマージしてRenderにデプロイしてください。'
          : 'API endpoint not found (404). Run Flutter with --dart-define=BACKEND_BASE_URL=http://localhost:8080 for local testing, or deploy the updated backend.';
    }
    if (response.statusCode == 401) {
      return _isJa
          ? '認証の有効期限が切れました (401)。一度ログアウトして再ログインしてください。'
          : 'Session expired (401). Please log out and log in again.';
    }
    try {
      if (response.body.isNotEmpty) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          final msg = decoded['message']?.toString();
          if (msg != null &&
              msg.isNotEmpty &&
              msg != 'Not Found' &&
              msg != 'No message available') {
            return msg;
          }
          final err = decoded['error']?.toString();
          if (err != null && err.isNotEmpty && err != 'Not Found') {
            return err;
          }
        }
      }
    } catch (_) {}
    return '$fallback (HTTP ${response.statusCode})';
  }

  Future<bool> _autoSaveSettings({
    String? usernameOverride,
    String? emailOverride,
    DateTime? birthdayOverride,
    bool clearBirthday = false,
    String? currencyOverride,
    String? languageOverride,
    bool? enableTodoListOverride,
    bool? enablePayrollOverride,
    bool? enableNotificationsOverride,
    bool? showBirthdayAgeOverride,
    bool showSuccessToast = false,
  }) async {
    final nextUsername = (usernameOverride ?? _savedUsername).trim();
    final nextEmail = (emailOverride ?? _savedEmail).trim();

    if (nextUsername.length < 3) {
      _showSnack(
        _isJa
            ? 'ユーザー名は3文字以上で入力してください。'
            : 'Username must be at least 3 characters.',
        isError: true,
      );
      return false;
    }

    if (nextEmail.isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(nextEmail)) {
      _showSnack(
        _isJa ? '有効なメールアドレスを入力してください。' : 'Please enter a valid email address.',
        isError: true,
      );
      return false;
    }

    final effectiveBday = clearBirthday
        ? null
        : (birthdayOverride ?? _birthday);
    final bdayStr = effectiveBday == null ? '' : _formatBirthday(effectiveBday);
    final nextCurrency = currencyOverride ?? _currency;
    final nextLanguage = languageOverride ?? _language;
    final nextTodo = enableTodoListOverride ?? _enableTodoList;
    final nextPayroll = enablePayrollOverride ?? _enablePayroll;
    final nextNotification = enableNotificationsOverride ?? _enableNotification;
    final nextShowBirthdayAge = showBirthdayAgeOverride ?? _showBirthdayAge;

    try {
      final response = await http.put(
        Uri.parse('${widget.backendBaseUrl}/api/auth/settings'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${widget.authToken}',
        },
        body: jsonEncode({
          'username': nextUsername,
          'email': nextEmail,
          'birthday': bdayStr,
          'currency': nextCurrency,
          'timezone': _timezone,
          'language': nextLanguage,
          'enableTodoList': nextTodo,
          'enablePayroll': nextPayroll,
          'enableNotifications': nextNotification,
          'showBirthdayAge': nextShowBirthdayAge,
          'setupComplete': true,
        }),
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = response.body.isNotEmpty
            ? jsonDecode(response.body) as Map<String, dynamic>
            : <String, dynamic>{};
        final updated = UserAppSettings.fromJson(data);
        await updated.saveToCache();
        final prefs = await SharedPreferences.getInstance();
        final updatedUser = data['username']?.toString() ?? nextUsername;
        await prefs.setString('auth_username', updatedUser);
        if (mounted) {
          setState(() {
            _savedUsername = updatedUser;
            _savedEmail = updated.email;
            _language = updated.language;
            _currency = updated.currency;
            _enableTodoList = updated.enableTodoList;
            _enablePayroll = updated.enablePayroll;
            _enableNotification = updated.enableNotifications;
            _showBirthdayAge = updated.showBirthdayAge;
            _birthday = updated.birthday.isNotEmpty
                ? DateTime.tryParse(updated.birthday)
                : null;
          });
        }
        widget.onSettingsUpdated(updated);
        if (showSuccessToast && mounted) {
          _showSnack(_isJa ? 'アカウント情報を更新しました。' : 'Account info updated.');
        }
        return true;
      } else {
        _showSnack(
          _extractFriendlyError(
            response,
            _isJa ? '設定の更新に失敗しました' : 'Failed to update settings',
          ),
          isError: true,
        );
        return false;
      }
    } catch (e) {
      _showSnack(
        _isJa ? 'サーバーに接続できませんでした: $e' : 'Could not reach server: $e',
        isError: true,
      );
      return false;
    }
  }

  Future<void> _showEditAccountDialog() async {
    final result = await showDialog(
      context: context,
      builder: (_) => _EditAccountDialog(
        backendBaseUrl: widget.backendBaseUrl,
        authToken: widget.authToken,
        initialUsername: _savedUsername,
        initialEmail: _savedEmail,
        currentSettings: UserAppSettings(
          timezone: _timezone,
          language: _language,
          email: _savedEmail,
          birthday: _birthday == null ? '' : _formatBirthday(_birthday),
          currency: _currency,
          enableTodoList: _enableTodoList,
          enablePayroll: _enablePayroll,
          enableNotifications: _enableNotification,
          showBirthdayAge: _showBirthdayAge,
          setupComplete: true,
        ),
        isJa: _isJa,
      ),
    );
    if (result != null && mounted) {
      final updated = result['settings'] as UserAppSettings;
      final updatedUsername = result['username'] as String;
      setState(() {
        _savedUsername = updatedUsername;
        _savedEmail = updated.email;
        _showBirthdayAge = updated.showBirthdayAge;
      });
      widget.onSettingsUpdated(updated);
      _showSnack(_isJa ? 'アカウント情報を更新しました。' : 'Account info updated.');
    }
  }

  Future<void> _pickBirthday() async {
    if (_birthday != null) return;
    final now = DateTime.now();
    final prev = _birthday;
    DateTime selectedDate = _birthday ?? DateTime(2000, 1, 1);
    final picked = await showCupertinoModalPopup<DateTime>(
      context: context,
      builder: (ctx) => SafeArea(
        top: false,
        child: Container(
          height: 280,
          color: CupertinoColors.systemBackground.resolveFrom(ctx),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  CupertinoButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: Text(_isJa ? 'キャンセル' : 'Cancel'),
                  ),
                  CupertinoButton(
                    onPressed: () => Navigator.of(ctx).pop(selectedDate),
                    child: Text(_isJa ? '完了' : 'Done'),
                  ),
                ],
              ),
              Expanded(
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.date,
                  initialDateTime: selectedDate,
                  minimumDate: DateTime(1920, 1, 1),
                  maximumDate: now,
                  onDateTimeChanged: (date) => selectedDate = date,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;

    final formatted = _formatBirthday(picked);
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(_isJa ? '誕生日の確認' : 'Confirm Birthday'),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _isJa
                ? '誕生日を $formatted に設定しますか？\n一度設定すると後から変更できません。'
                : 'Set your birthday to $formatted?\nOnce saved, your birthday cannot be changed.',
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_isJa ? 'キャンセル' : 'Cancel'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(_isJa ? '確定' : 'Confirm'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      setState(() => _birthday = picked);
      final ok = await _autoSaveSettings(birthdayOverride: picked);
      if (!ok && mounted) {
        setState(() => _birthday = prev);
      }
    }
  }

  Future<void> _showChangePasswordDialog() async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    bool obscure1 = true;
    bool obscure2 = true;
    bool obscure3 = true;
    bool submitting = false;
    String? errText;

    final changed = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => CupertinoAlertDialog(
          title: Text(_isJa ? 'パスワードを変更' : 'Change Password'),
          content: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              children: [
                CupertinoTextField(
                  controller: currentCtrl,
                  obscureText: obscure1,
                  placeholder: _isJa ? '現在のパスワード' : 'Current Password',
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  suffix: GestureDetector(
                    onTap: () => setDialogState(() => obscure1 = !obscure1),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(
                        obscure1
                            ? CupertinoIcons.eye_slash
                            : CupertinoIcons.eye,
                        size: 18,
                        color: appleSecondaryLabel,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                CupertinoTextField(
                  controller: newCtrl,
                  obscureText: obscure2,
                  placeholder: _isJa ? '新しいパスワード' : 'New Password',
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  suffix: GestureDetector(
                    onTap: () => setDialogState(() => obscure2 = !obscure2),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(
                        obscure2
                            ? CupertinoIcons.eye_slash
                            : CupertinoIcons.eye,
                        size: 18,
                        color: appleSecondaryLabel,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                CupertinoTextField(
                  controller: confirmCtrl,
                  obscureText: obscure3,
                  placeholder: _isJa ? '新しいパスワード（確認）' : 'Confirm New Password',
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  suffix: GestureDetector(
                    onTap: () => setDialogState(() => obscure3 = !obscure3),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(
                        obscure3
                            ? CupertinoIcons.eye_slash
                            : CupertinoIcons.eye,
                        size: 18,
                        color: appleSecondaryLabel,
                      ),
                    ),
                  ),
                ),
                if (errText != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errText!,
                    style: const TextStyle(color: appleRed, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(false),
              child: Text(_isJa ? 'キャンセル' : 'Cancel'),
            ),
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: submitting
                  ? null
                  : () async {
                      if (newCtrl.text.length < 6) {
                        setDialogState(
                          () => errText = _isJa
                              ? '6文字以上で入力してください。'
                              : 'Minimum 6 characters required.',
                        );
                        return;
                      }
                      if (newCtrl.text != confirmCtrl.text) {
                        setDialogState(
                          () => errText = _isJa
                              ? '新しいパスワードが一致しません。'
                              : 'New passwords do not match.',
                        );
                        return;
                      }
                      setDialogState(() {
                        submitting = true;
                        errText = null;
                      });
                      try {
                        final res = await http.post(
                          Uri.parse(
                            '${widget.backendBaseUrl}/api/auth/change-password',
                          ),
                          headers: {
                            'Content-Type': 'application/json',
                            'Authorization': 'Bearer ${widget.authToken}',
                          },
                          body: jsonEncode({
                            'currentPassword': currentCtrl.text,
                            'newPassword': newCtrl.text,
                          }),
                        );
                        if (!ctx.mounted) return;
                        if (res.statusCode == 200) {
                          Navigator.of(ctx).pop(true);
                          return;
                        }
                        setDialogState(() {
                          errText = _extractFriendlyError(
                            res,
                            _isJa
                                ? 'パスワードの変更に失敗しました。'
                                : 'Failed to change password.',
                          );
                          submitting = false;
                        });
                      } catch (e) {
                        if (ctx.mounted) {
                          setDialogState(() {
                            errText = _isJa
                                ? 'サーバーに接続できませんでした: $e'
                                : 'Network error: $e';
                            submitting = false;
                          });
                        }
                      }
                    },
              child: Text(_isJa ? '変更する' : 'Update'),
            ),
          ],
        ),
      ),
    );

    currentCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();

    if (changed == true && mounted) {
      _showSnack(_isJa ? 'パスワードを変更しました。' : 'Password changed successfully.');
    }
  }

  Future<void> _showLogoutConfirmDialog() async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(_isJa ? 'ログアウト' : 'Log Out'),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _isJa ? '本当にログアウトしますか？' : 'Are you sure you want to log out?',
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_isJa ? 'キャンセル' : 'Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(_isJa ? 'ログアウト' : 'Log Out'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      widget.onLogout();
    }
  }

  Future<void> _showDeleteAccountDialog() async {
    final passwordCtrl = TextEditingController();
    bool obscure = true;
    String? step1Error;

    // Step 1: Apple UI Password Confirmation
    final enteredPassword = await showCupertinoDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => CupertinoAlertDialog(
          title: Text(_isJa ? 'アカウント削除の確認' : 'Delete Account'),
          content: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              children: [
                Text(
                  _isJa
                      ? '本人確認のためパスワードを入力してください。'
                      : 'Enter your password to verify your identity.',
                ),
                const SizedBox(height: 12),
                CupertinoTextField(
                  controller: passwordCtrl,
                  obscureText: obscure,
                  autofocus: true,
                  placeholder: _isJa ? 'パスワード' : 'Password',
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  suffix: GestureDetector(
                    onTap: () => setDialogState(() => obscure = !obscure),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(
                        obscure ? CupertinoIcons.eye_slash : CupertinoIcons.eye,
                        size: 18,
                        color: appleSecondaryLabel,
                      ),
                    ),
                  ),
                ),
                if (step1Error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    step1Error!,
                    style: const TextStyle(color: appleRed, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: Text(_isJa ? 'キャンセル' : 'Cancel'),
            ),
            CupertinoDialogAction(
              isDestructiveAction: true,
              onPressed: () {
                if (passwordCtrl.text.isEmpty) {
                  setDialogState(() {
                    step1Error = _isJa
                        ? 'パスワードを入力してください。'
                        : 'Please enter your password.';
                  });
                  return;
                }
                Navigator.of(ctx).pop(passwordCtrl.text);
              },
              child: Text(_isJa ? '次へ' : 'Continue'),
            ),
          ],
        ),
      ),
    );

    passwordCtrl.dispose();
    if (enteredPassword == null || enteredPassword.isEmpty || !mounted) return;

    // Step 2: Apple UI Permanent Deletion ("Never Recover") Confirmation
    final confirmedForever = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(_isJa ? '完全に削除しますか？' : 'Permanently Delete Account?'),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _isJa
                ? 'この操作は取り消せません。アカウントとすべての予定・To-Doデータは完全に削除され、二度と復元できません。'
                : 'This action cannot be undone. Your account and all data will be permanently deleted and can never be recovered.',
          ),
        ),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_isJa ? 'キャンセル' : 'Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(_isJa ? '永久に削除' : 'Delete Forever'),
          ),
        ],
      ),
    );

    if (confirmedForever != true || !mounted) return;

    try {
      final res = await http.delete(
        Uri.parse('${widget.backendBaseUrl}/api/auth/account'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${widget.authToken}',
        },
        body: jsonEncode({'password': enteredPassword}),
      );

      if (!mounted) return;
      if (res.statusCode == 200) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.clear();
        if (mounted) widget.onLogout();
        return;
      }

      _showSnack(
        _extractFriendlyError(
          res,
          _isJa ? 'アカウントの削除に失敗しました。' : 'Failed to delete account.',
        ),
        isError: true,
      );
    } catch (e) {
      if (mounted) {
        _showSnack(
          _isJa ? 'サーバーに接続できませんでした: $e' : 'Network error: $e',
          isError: true,
        );
      }
    }
  }

  void _showSnack(String msg, {bool isError = false, bool floating = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.clearSnackBars();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? appleRed : const Color(0xFF34C759),
        behavior: floating ? SnackBarBehavior.floating : null,
      ),
    );
  }

  String _inquiryCategoryLabel(String category) {
    if (_isJa) {
      return switch (category) {
        'CALENDAR' => 'カレンダー・アプリ機能',
        'BUG' => '不具合報告',
        'UI' => 'UI・デザイン改善',
        'FEATURE' => '新機能',
        _ => '一般的なお問い合わせ',
      };
    }
    return switch (category) {
      'CALENDAR' => 'Calendar / App Feature',
      'BUG' => 'Bug Report',
      'UI' => 'UI / Design Improvement',
      'FEATURE' => 'New Feature',
      _ => 'General Inquiry',
    };
  }

  ({bool eligible, String ruleCategory, String reason})
  _evaluateInquiryEligibility({
    required String category,
    required String title,
    required String description,
    required bool autoUpdateRequested,
  }) {
    ({bool eligible, String ruleCategory, String reason}) result(
      bool eligible,
      String ruleCategory,
      String en,
      String ja,
    ) => (
      eligible: eligible,
      ruleCategory: ruleCategory,
      reason: _isJa ? ja : en,
    );

    final trimmedTitle = title.trim();
    final trimmedDescription = description.trim();
    if (!autoUpdateRequested) {
      return result(
        false,
        'NEEDS_APPROVAL',
        'Copilot auto-update was not requested.',
        'Copilotによる自動改善がリクエストされていません。',
      );
    }
    if (trimmedTitle.length < 4 || trimmedDescription.length < 10) {
      return result(
        false,
        'NEEDS_APPROVAL',
        'The subject must be at least 4 characters and details at least 10 characters.',
        '件名は4文字以上、お問い合わせ内容は10文字以上で入力してください。',
      );
    }

    final content = '$trimmedTitle $trimmedDescription'.toLowerCase();
    if (_personalAccountInquiryKeywords.any(content.contains)) {
      return result(
        false,
        'NEEDS_APPROVAL',
        'Personal account support requests require owner approval.',
        '個人アカウントのサポート依頼はオーナーの承認が必要です。',
      );
    }
    if (category == 'UI' || category == 'BUG') {
      return result(
        true,
        'EXISTING_UI_OR_FIX',
        'Existing UI changes and bug fixes are eligible for Copilot auto-update.',
        '既存UIの変更・不具合修正は自動編集対象です。',
      );
    }
    if (category == 'CALENDAR' || category == 'FEATURE') {
      for (final domain in _inquiryDomainKeywords.entries) {
        if (domain.value.any(content.contains)) {
          final domainName = _isJa
              ? switch (domain.key) {
                  'Calendar' => 'カレンダー',
                  'To-Do List' => 'To-Do List',
                  _ => 'Payroll',
                }
              : domain.key;
          return result(
            true,
            'CORE_DOMAIN_NEW_FEATURE',
            'The request matches the $domainName domain.',
            'リクエストが$domainName関連に該当します。',
          );
        }
      }
      return result(
        false,
        'NEEDS_APPROVAL',
        'New features must relate to Calendar, To-Do List, or Payroll.',
        '新機能はCalendar / To-Do List / Payrollに関するもののみ自動編集対象です。',
      );
    }
    return result(
      false,
      'NEEDS_APPROVAL',
      'General inquiries require owner approval.',
      '一般的なお問い合わせはオーナーの承認が必要です。',
    );
  }

  Future<void> _showInquiryForm() async {
    final subjectController = TextEditingController();
    final detailsController = TextEditingController();
    var category = 'CALENDAR';
    var autoUpdateRequested = true;
    var submitting = false;
    String? errorText;

    try {
      await showCupertinoModalPopup<void>(
        context: context,
        builder: (sheetContext) => StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final maxHeight = MediaQuery.of(sheetContext).size.height * 0.92;
            final eligibility = _evaluateInquiryEligibility(
              category: category,
              title: subjectController.text,
              description: detailsController.text,
              autoUpdateRequested: autoUpdateRequested,
            );

            Future<void> chooseCategory() async {
              final selected = await showCupertinoModalPopup<String>(
                context: sheetContext,
                builder: (actionContext) => CupertinoActionSheet(
                  title: Text(_isJa ? 'お問い合わせの種類' : 'Inquiry Category'),
                  actions: [
                    for (final option in [
                      'CALENDAR',
                      'BUG',
                      'UI',
                      'FEATURE',
                      'GENERAL',
                    ])
                      CupertinoActionSheetAction(
                        onPressed: () =>
                            Navigator.of(actionContext).pop(option),
                        child: Text(_inquiryCategoryLabel(option)),
                      ),
                  ],
                  cancelButton: CupertinoActionSheetAction(
                    onPressed: () => Navigator.of(actionContext).pop(),
                    child: Text(_isJa ? 'キャンセル' : 'Cancel'),
                  ),
                ),
              );
              if (selected != null && sheetContext.mounted) {
                setSheetState(() {
                  category = selected;
                  autoUpdateRequested = selected != 'GENERAL';
                  errorText = null;
                });
              }
            }

            Future<void> submitInquiry() async {
              final title = subjectController.text.trim();
              final description = detailsController.text.trim();
              if (title.isEmpty || description.isEmpty) {
                setSheetState(() {
                  errorText = _isJa
                      ? '件名とお問い合わせ内容を入力してください。'
                      : 'Please enter both a subject and details.';
                });
                return;
              }

              setSheetState(() {
                submitting = true;
                errorText = null;
              });
              try {
                final response = await http.post(
                  Uri.parse('${widget.backendBaseUrl}/api/inquiries'),
                  headers: {
                    'Content-Type': 'application/json',
                    'Authorization': 'Bearer ${widget.authToken}',
                  },
                  body: jsonEncode({
                    'category': category,
                    'title': title,
                    'description': description,
                    'autoUpdateRequested': autoUpdateRequested,
                  }),
                );
                if (response.statusCode != 201) {
                  throw Exception(
                    _extractFriendlyError(
                      response,
                      _isJa
                          ? 'お問い合わせを送信できませんでした。'
                          : 'Could not submit the inquiry.',
                    ),
                  );
                }
                final decoded = jsonDecode(response.body);
                if (decoded is! Map<String, dynamic> ||
                    decoded['issueNumber'] == null) {
                  throw const FormatException('Invalid inquiry response');
                }
                final issueNumber = decoded['issueNumber'].toString();
                final copilotTriggered = decoded['copilotTriggered'] == true;
                if (!sheetContext.mounted) return;
                Navigator.of(sheetContext).pop();
                _showSnack(
                  _isJa
                      ? 'Issue #$issueNumber を送信しました。Copilot自動改善: ${copilotTriggered ? 'リクエスト済み' : 'なし'}'
                      : 'Submitted as Issue #$issueNumber. Copilot auto-update: ${copilotTriggered ? 'requested' : 'not requested'}.',
                  floating: true,
                );
              } catch (e) {
                if (sheetContext.mounted) {
                  setSheetState(() {
                    errorText = e.toString().replaceFirst('Exception: ', '');
                  });
                }
              } finally {
                if (sheetContext.mounted) {
                  setSheetState(() => submitting = false);
                }
              }
            }

            return SafeArea(
              top: false,
              child: Material(
                color: appleGroupedBg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(18),
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxHeight),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _isJa
                                    ? 'お問い合わせ・機能リクエスト'
                                    : 'Contact & Feature Request',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed: submitting
                                  ? null
                                  : () => Navigator.of(sheetContext).pop(),
                              child: Text(_isJa ? '閉じる' : 'Close'),
                            ),
                          ],
                        ),
                      ),
                      Flexible(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                          children: [
                            Text(
                              _isJa
                                  ? '内容はGitHub Issueとして公開されます。パスワードなどの機密情報は入力しないでください。'
                                  : 'Your details will be posted publicly as a GitHub issue. Do not include passwords or sensitive information.',
                              style: const TextStyle(
                                fontSize: 13,
                                color: appleSecondaryLabel,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _isJa
                                        ? '自動編集の判定ルール'
                                        : 'Auto-edit eligibility rules',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    _isJa
                                        ? '1. 既存UIの変更・不具合修正 → すべて自動編集対象\n2. 新機能 → Calendar / To-Do List / Payrollに関するもののみ自動編集対象\n3. それ以外 → オーナー承認待ち'
                                        : '1. Existing UI changes and bug fixes → all are eligible for Copilot auto-update\n2. New features → only Calendar, To-Do List, or Payroll\n3. Everything else → waits for owner approval',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: appleSecondaryLabel,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    _isJa
                                        ? '自動編集にはリクエストのオン、件名4文字以上、内容10文字以上が必要です。個人アカウントのサポート依頼は対象外です。'
                                        : 'Auto-update requires the switch to be on, a subject of at least 4 characters, and details of at least 10 characters. Personal account support requests are excluded.',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: appleSecondaryLabel,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              _isJa ? '種類' : 'Category',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 6),
                            CupertinoButton(
                              color: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              onPressed: chooseCategory,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _inquiryCategoryLabel(category),
                                      style: const TextStyle(
                                        color: Colors.black,
                                      ),
                                    ),
                                  ),
                                  const Icon(
                                    CupertinoIcons.chevron_up_chevron_down,
                                    size: 16,
                                    color: appleSecondaryLabel,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            CupertinoTextField(
                              controller: subjectController,
                              placeholder: _isJa ? '件名' : 'Subject',
                              maxLength: 200,
                              padding: const EdgeInsets.all(14),
                              onChanged: (_) => setSheetState(() {}),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            const SizedBox(height: 12),
                            CupertinoTextField(
                              controller: detailsController,
                              placeholder: _isJa ? 'お問い合わせ内容' : 'Details',
                              maxLines: 5,
                              minLines: 4,
                              maxLength: 10000,
                              padding: const EdgeInsets.all(14),
                              onChanged: (_) => setSheetState(() {}),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _isJa
                                        ? 'Copilotによる自動改善をリクエスト'
                                        : 'Request Auto-Update via Copilot',
                                    style: const TextStyle(fontSize: 14),
                                  ),
                                ),
                                CupertinoSwitch(
                                  activeTrackColor: appleRed,
                                  value: autoUpdateRequested,
                                  onChanged: (value) => setSheetState(
                                    () => autoUpdateRequested = value,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: eligibility.eligible
                                    ? const Color(0xFFE8F8EE)
                                    : const Color(0xFFFFF3E8),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    eligibility.eligible
                                        ? CupertinoIcons
                                              .check_mark_circled_solid
                                        : CupertinoIcons.clock_solid,
                                    size: 18,
                                    color: eligibility.eligible
                                        ? const Color(0xFF248A3D)
                                        : const Color(0xFFB05A00),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          eligibility.eligible
                                              ? (_isJa
                                                    ? '自動編集対象'
                                                    : 'Copilot auto-update eligible')
                                              : (_isJa
                                                    ? '承認待ちとして送信'
                                                    : 'Will be sent for owner approval'),
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          eligibility.reason,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (errorText != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                errorText!,
                                style: const TextStyle(
                                  color: appleRed,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                            const SizedBox(height: 8),
                            CupertinoButton.filled(
                              onPressed: submitting ? null : submitInquiry,
                              child: submitting
                                  ? const CupertinoActivityIndicator(
                                      color: Colors.white,
                                    )
                                  : Text(_isJa ? '送信する' : 'Submit'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );
    } finally {
      subjectController.dispose();
      detailsController.dispose();
    }
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: appleSecondaryLabel,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: appleGroupedBg,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              // ACCOUNT & PROFILE (Single shared Edit button for Username & Email)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      (_isJa ? 'アカウント・プロフィール' : 'Account & Profile')
                          .toUpperCase(),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: appleSecondaryLabel,
                        letterSpacing: 0.4,
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: _showEditAccountDialog,
                      icon: const Icon(
                        CupertinoIcons.pencil,
                        size: 14,
                        color: appleRed,
                      ),
                      label: Text(
                        _isJa ? '編集' : 'Edit',
                        style: const TextStyle(color: appleRed, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(
                        CupertinoIcons.person_fill,
                        color: appleRed,
                      ),
                      title: Row(
                        children: [
                          Text(_isJa ? 'ユーザー名' : 'Username'),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              _savedUsername,
                              textAlign: TextAlign.end,
                              maxLines: 1,
                              style: const TextStyle(
                                fontSize: 24,
                                color: Colors.black,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, indent: 54, color: appleHairline),
                    ListTile(
                      leading: const Icon(CupertinoIcons.mail, color: appleRed),
                      title: Row(
                        children: [
                          Text(_isJa ? 'メールアドレス' : 'Email Address'),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              _savedEmail.isEmpty
                                  ? (_isJa ? '未設定' : 'Not set')
                                  : _savedEmail,
                              textAlign: TextAlign.end,
                              maxLines: 1,
                              style: const TextStyle(
                                color: appleSecondaryLabel,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, indent: 54, color: appleHairline),
                    ListTile(
                      leading: const Icon(CupertinoIcons.gift, color: appleRed),
                      title: Text(_isJa ? '誕生日' : 'Birthday'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _formatBirthday(_birthday),
                            style: const TextStyle(
                              color: appleSecondaryLabel,
                              fontSize: 14,
                            ),
                          ),
                          if (_birthday == null) ...[
                            const SizedBox(width: 4),
                            const Icon(
                              CupertinoIcons.chevron_forward,
                              size: 16,
                              color: appleSecondaryLabel,
                            ),
                          ],
                        ],
                      ),
                      onTap: _birthday == null ? _pickBirthday : null,
                    ),
                  ],
                ),
              ),

              // PREFERENCES
              _sectionHeader(_isJa ? '一般設定' : 'Preferences'),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    // 1. Language Settings
                    ListTile(
                      leading: const Icon(
                        CupertinoIcons.globe,
                        color: appleRed,
                      ),
                      title: Text(_isJa ? '言語' : 'Language'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _language == 'ja' ? '日本語 (Japanese)' : 'English',
                            style: const TextStyle(
                              color: appleSecondaryLabel,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Icon(
                            CupertinoIcons.chevron_up_chevron_down,
                            size: 16,
                            color: appleSecondaryLabel,
                          ),
                        ],
                      ),
                      onTap: () async {
                        final selected = await showCupertinoModalPopup<String>(
                          context: context,
                          builder: (ctx) => CupertinoActionSheet(
                            title: Text(_isJa ? '言語を選択' : 'Select Language'),
                            actions: [
                              CupertinoActionSheetAction(
                                onPressed: () => Navigator.of(ctx).pop('en'),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Text('English'),
                                    if (_language == 'en') ...[
                                      const SizedBox(width: 8),
                                      const Icon(
                                        CupertinoIcons.checkmark,
                                        size: 17,
                                        color: appleRed,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              CupertinoActionSheetAction(
                                onPressed: () => Navigator.of(ctx).pop('ja'),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Text('日本語 (Japanese)'),
                                    if (_language == 'ja') ...[
                                      const SizedBox(width: 8),
                                      const Icon(
                                        CupertinoIcons.checkmark,
                                        size: 17,
                                        color: appleRed,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                            cancelButton: CupertinoActionSheetAction(
                              isDefaultAction: true,
                              onPressed: () => Navigator.of(ctx).pop(null),
                              child: Text(_isJa ? 'キャンセル' : 'Cancel'),
                            ),
                          ),
                        );
                        if (selected != null && selected != _language) {
                          final prev = _language;
                          setState(() => _language = selected);
                          final ok = await _autoSaveSettings(
                            languageOverride: selected,
                          );
                          if (!ok && mounted) {
                            setState(() => _language = prev);
                          }
                        }
                      },
                    ),

                    // Birthday event display
                    ListTile(
                      leading: const Icon(CupertinoIcons.gift, color: appleRed),
                      title: Text(
                        _isJa ? '誕生日イベントの年齢表示' : 'Show Age on Birthday Events',
                      ),
                      trailing: CupertinoSwitch(
                        activeTrackColor: appleRed,
                        value: _showBirthdayAge,
                        onChanged: (value) async {
                          final previous = _showBirthdayAge;
                          setState(() => _showBirthdayAge = value);
                          final ok = await _autoSaveSettings(
                            showBirthdayAgeOverride: value,
                          );
                          if (!ok && mounted) {
                            setState(() => _showBirthdayAge = previous);
                          }
                        },
                      ),
                    ),
                    const Divider(height: 1, indent: 54, color: appleHairline),
                    ListTile(
                      leading: const Icon(
                        CupertinoIcons.checkmark_circle,
                        color: appleRed,
                      ),
                      title: Text(_isJa ? 'Todoリスト' : 'Todo List'),
                      subtitle: Text(
                        _isJa
                            ? 'タスクや締切を管理し、カレンダーと連携します'
                            : 'Manage tasks and deadlines synced with your calendar',
                        style: const TextStyle(
                          fontSize: 12,
                          color: appleSecondaryLabel,
                        ),
                      ),
                      trailing: CupertinoSwitch(
                        activeTrackColor: appleRed,
                        value: _enableTodoList,
                        onChanged: (v) async {
                          final prev = _enableTodoList;
                          setState(() => _enableTodoList = v);
                          final ok = await _autoSaveSettings(
                            enableTodoListOverride: v,
                          );
                          if (!ok && mounted) {
                            setState(() => _enableTodoList = prev);
                          }
                        },
                      ),
                    ),

                    // 3. Payroll Page Setting
                    const Divider(height: 1, indent: 54, color: appleHairline),
                    ListTile(
                      leading: const Icon(
                        CupertinoIcons.money_dollar_circle,
                        color: appleRed,
                      ),
                      title: Text(_isJa ? '給与計算' : 'Payroll'),
                      subtitle: Text(
                        _isJa
                            ? '勤務予定から見込み給与を計算します'
                            : 'Estimate earnings from scheduled Job shifts',
                        style: const TextStyle(
                          fontSize: 12,
                          color: appleSecondaryLabel,
                        ),
                      ),
                      trailing: CupertinoSwitch(
                        activeTrackColor: appleRed,
                        value: _enablePayroll,
                        onChanged: (v) async {
                          final prev = _enablePayroll;
                          setState(() => _enablePayroll = v);
                          final ok = await _autoSaveSettings(
                            enablePayrollOverride: v,
                          );
                          if (!ok && mounted) {
                            setState(() => _enablePayroll = prev);
                          }
                        },
                      ),
                    ),

                    // 4.Payroll Currency(通貨) Picker
                    if (_enablePayroll) ...[
                      const Divider(
                        height: 1,
                        indent: 54,
                        color: appleHairline,
                      ),
                      ListTile(
                        leading: const Icon(
                          CupertinoIcons.money_dollar_circle,
                          color: appleRed,
                        ),
                        title: Text(_isJa ? '通貨' : 'Currency'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _currency == 'JPY' ? '¥ (JPY)' : '\$ (USD)',
                              style: const TextStyle(
                                color: appleSecondaryLabel,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(width: 6),
                            const Icon(
                              CupertinoIcons.chevron_up_chevron_down,
                              size: 16,
                              color: appleSecondaryLabel,
                            ),
                          ],
                        ),
                        onTap: () async {
                          final selected =
                              await showCupertinoModalPopup<String>(
                                context: context,
                                builder: (ctx) => CupertinoActionSheet(
                                  title: Text(
                                    _isJa ? '通貨を選択' : 'Select Currency',
                                  ),
                                  actions: [
                                    CupertinoActionSheetAction(
                                      onPressed: () =>
                                          Navigator.of(ctx).pop('USD'),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          const Text('\$ (USD)'),
                                          if (_currency == 'USD') ...[
                                            const SizedBox(width: 8),
                                            const Icon(
                                              CupertinoIcons.checkmark,
                                              size: 17,
                                              color: appleRed,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    CupertinoActionSheetAction(
                                      onPressed: () =>
                                          Navigator.of(ctx).pop('JPY'),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          const Text('¥ (JPY)'),
                                          if (_currency == 'JPY') ...[
                                            const SizedBox(width: 8),
                                            const Icon(
                                              CupertinoIcons.checkmark,
                                              size: 17,
                                              color: appleRed,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                  cancelButton: CupertinoActionSheetAction(
                                    isDefaultAction: true,
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(null),
                                    child: Text(_isJa ? 'キャンセル' : 'Cancel'),
                                  ),
                                ),
                              );
                          if (selected != null && selected != _currency) {
                            final prev = _currency;
                            setState(() => _currency = selected);
                            final ok = await _autoSaveSettings(
                              currencyOverride: selected,
                            );
                            if (!ok && mounted) {
                              setState(() => _currency = prev);
                            }
                          }
                        },
                      ),
                    ],

                    // 5. Notification Setting
                    const Divider(height: 1, indent: 54, color: appleHairline),
                    ListTile(
                      leading: const Icon(
                        CupertinoIcons.bell_fill,
                        color: appleRed,
                      ),
                      title: Text(_isJa ? '通知' : 'Notifications'),
                      subtitle: Text(
                        _isJa
                            ? '通知が有効な予定を事前にお知らせします'
                            : 'Receive reminders for events with alerts enabled',
                        style: const TextStyle(
                          fontSize: 12,
                          color: appleSecondaryLabel,
                        ),
                      ),
                      trailing: CupertinoSwitch(
                        activeTrackColor: appleRed,
                        value: _enableNotification,
                        onChanged: (v) async {
                          final prev = _enableNotification;
                          setState(() => _enableNotification = v);
                          if (v) {
                            await requestBrowserNotificationPermission();
                          }
                          final ok = await _autoSaveSettings(
                            enableNotificationsOverride: v,
                          );
                          if (!ok && mounted) {
                            setState(() => _enableNotification = prev);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),

              _sectionHeader(
                _isJa ? 'お問い合わせ・機能リクエスト' : 'Contact & Feature Request',
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  child: ListTile(
                    leading: const Icon(
                      CupertinoIcons.chat_bubble_2_fill,
                      color: appleRed,
                    ),
                    title: Text(
                      _isJa ? 'お問い合わせ・機能リクエスト' : 'Contact & Feature Request',
                    ),
                    subtitle: Text(
                      _isJa
                          ? 'ご質問や改善のご提案をお送りください'
                          : 'Send a question, bug report, or product suggestion',
                      style: const TextStyle(
                        fontSize: 12,
                        color: appleSecondaryLabel,
                      ),
                    ),
                    trailing: const Icon(
                      CupertinoIcons.chevron_forward,
                      size: 16,
                      color: appleSecondaryLabel,
                    ),
                    onTap: _showInquiryForm,
                  ),
                ),
              ),

              // SECURITY & ACCOUNT MANAGEMENT
              _sectionHeader(
                _isJa ? 'セキュリティ・アカウント管理' : 'Security & Account Manage',
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    // Change Password
                    ListTile(
                      leading: const Icon(
                        CupertinoIcons.lock_rotation,
                        color: appleRed,
                      ),
                      title: Text(_isJa ? 'パスワードを変更' : 'Change Password'),
                      trailing: const Icon(
                        CupertinoIcons.chevron_forward,
                        size: 16,
                        color: appleSecondaryLabel,
                      ),
                      onTap: _showChangePasswordDialog,
                    ),

                    //Log Out
                    const Divider(height: 1, indent: 54, color: appleHairline),
                    ListTile(
                      leading: const Icon(
                        CupertinoIcons.square_arrow_right,
                        color: appleRed,
                      ),
                      title: Text(_isJa ? 'ログアウト' : 'Log Out'),
                      trailing: const Icon(
                        CupertinoIcons.chevron_forward,
                        size: 16,
                        color: appleSecondaryLabel,
                      ),
                      onTap: _showLogoutConfirmDialog,
                    ),

                    //Delete Account
                    const Divider(height: 1, indent: 54, color: appleHairline),
                    ListTile(
                      leading: const Icon(
                        CupertinoIcons.trash,
                        color: appleRed,
                      ),
                      title: Text(
                        _isJa ? 'アカウントを削除' : 'Delete Account',
                        style: const TextStyle(
                          color: appleRed,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      trailing: const Icon(
                        CupertinoIcons.chevron_forward,
                        size: 16,
                        color: appleRed,
                      ),
                      onTap: _showDeleteAccountDialog,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditAccountDialog extends StatefulWidget {
  final String backendBaseUrl;
  final String authToken;
  final String initialUsername;
  final String initialEmail;
  final UserAppSettings currentSettings;
  final bool isJa;

  const _EditAccountDialog({
    required this.backendBaseUrl,
    required this.authToken,
    required this.initialUsername,
    required this.initialEmail,
    required this.currentSettings,
    required this.isJa,
  });

  @override
  State<_EditAccountDialog> createState() => _EditAccountDialogState();
}

class _EditAccountDialogState extends State<_EditAccountDialog> {
  late final TextEditingController _usernameCtrl;
  late final TextEditingController _emailCtrl;
  bool _submitting = false;
  String? _errText;

  @override
  void initState() {
    super.initState();
    _usernameCtrl = TextEditingController(text: widget.initialUsername);
    _emailCtrl = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final nextUsername = _usernameCtrl.text.trim();
    final nextEmail = _emailCtrl.text.trim();

    if (nextUsername.length < 3) {
      setState(
        () => _errText = widget.isJa
            ? 'ユーザー名は3文字以上で入力してください。'
            : 'Username must be at least 3 characters.',
      );
      return;
    }
    if (nextEmail.isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(nextEmail)) {
      setState(
        () => _errText = widget.isJa
            ? '有効なメールアドレスを入力してください。'
            : 'Please enter a valid email address.',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _errText = null;
    });

    try {
      final res = await http.put(
        Uri.parse('${widget.backendBaseUrl}/api/auth/settings'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${widget.authToken}',
        },
        body: jsonEncode({
          'username': nextUsername,
          'email': nextEmail,
          'birthday': widget.currentSettings.birthday,
          'currency': widget.currentSettings.currency,
          'timezone': widget.currentSettings.timezone,
          'language': widget.currentSettings.language,
          'enableTodoList': widget.currentSettings.enableTodoList,
          'enablePayroll': widget.currentSettings.enablePayroll,
          'enableNotifications': widget.currentSettings.enableNotifications,
          'showBirthdayAge': widget.currentSettings.showBirthdayAge,
          'setupComplete': true,
        }),
      );

      if (!mounted) return;
      if (res.statusCode == 200) {
        final Map<String, dynamic> data = res.body.isNotEmpty
            ? jsonDecode(res.body) as Map<String, dynamic>
            : <String, dynamic>{};
        final updated = UserAppSettings.fromJson(data);
        await updated.saveToCache();
        final prefs = await SharedPreferences.getInstance();
        final updatedUser = data['username']?.toString() ?? nextUsername;
        await prefs.setString('auth_username', updatedUser);
        if (!mounted) return;
        Navigator.of(
          context,
        ).pop({'settings': updated, 'username': updatedUser});
        return;
      }

      String message = widget.isJa
          ? 'アカウント情報の更新に失敗しました。'
          : 'Failed to update account info.';
      if (res.body.isNotEmpty) {
        final body = jsonDecode(res.body);
        if (body is Map<String, dynamic>) {
          final err = body['error']?.toString();
          if (err != null && err.isNotEmpty && err != 'Not Found') {
            message = err;
          }
        }
      }
      setState(() {
        _errText = message;
        _submitting = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _errText = widget.isJa ? 'サーバーに接続できませんでした: $e' : 'Network error: $e';
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.isJa ? 'アカウント情報を編集' : 'Edit Account'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _usernameCtrl,
            autofocus: true,
            decoration: InputDecoration(
              labelText: widget.isJa ? 'ユーザー名' : 'Username',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: widget.isJa ? 'メールアドレス' : 'Email Address',
              hintText: 'name@example.com',
            ),
          ),
          if (_errText != null) ...[
            const SizedBox(height: 10),
            Text(
              _errText!,
              style: const TextStyle(color: Color(0xFFFF3B30), fontSize: 13),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(null),
          child: Text(widget.isJa ? 'キャンセル' : 'Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFFF3B30),
          ),
          onPressed: _submitting ? null : _submit,
          child: Text(widget.isJa ? '保存' : 'Save'),
        ),
      ],
    );
  }
}
