import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:calendar_frontend/app_theme.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calendar_frontend/user_app_settings.dart';
import 'package:calendar_frontend/widgets/onboarding_setup_page.dart';
import 'package:calendar_frontend/backend_availability_service.dart';

class LoginPage extends StatefulWidget {
  final String backendBaseUrl;
  final String? language;
  final void Function(
    String token,
    String username,
    UserAppSettings settings,
    bool isRegisterMode,
  )
  onLoginSuccess;
  const LoginPage({
    super.key,
    required this.backendBaseUrl,
    required this.onLoginSuccess,
    this.language,
  });

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isRegisterMode = false;
  bool _isSubmitting = false;
  bool _obscurePassword = true;
  bool _isJapanese = false;
  String? _errorMessage;
  String? _successMessage;

  @override
  void initState() {
    super.initState();
    _isJapanese = widget.language == 'ja';
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _sumbmitAuth() async {
    if (_isSubmitting) return;
    final identifierOrUsername = _usernameController.text.trim();
    final password = _passwordController.text;

    if (identifierOrUsername.isEmpty || password.isEmpty) {
      setState(() {
        _errorMessage = _isJapanese
            ? 'すべての必須項目を入力してください。'
            : 'Please fill in all required fields.';
        _successMessage = null;
      });
      return;
    }

    if (_isRegisterMode && identifierOrUsername.length < 3) {
      setState(() {
        _errorMessage = _isJapanese
            ? 'ユーザー名は3文字以上にしてください。'
            : 'Username must be at least 3 characters.';
        _successMessage = null;
      });
      return;
    }
    if (_isRegisterMode && password.length < 6) {
      setState(() {
        _errorMessage = _isJapanese
            ? 'パスワードは6文字以上にしてください。'
            : 'Password must be at least 6 characters.';
        _successMessage = null;
      });
      return;
    }

    if (_isRegisterMode) {
      final result = await Navigator.of(context).push<dynamic>(
        MaterialPageRoute(
          builder: (_) => OnboardingSetupPage(
            backendBaseUrl: widget.backendBaseUrl,
            authToken: '',
            username: identifierOrUsername,
            password: password,
            deferredRegistration: true,
            language: _isJapanese ? 'ja' : 'en',
            initialSettings: UserAppSettings(
              language: _isJapanese ? 'ja' : 'en',
              setupComplete: false,
            ),
            onSetupComplete: (_) {},
            onRegistrationSuccess: (token, username, settings) {
              widget.onLoginSuccess(token, username, settings, false);
            },
          ),
        ),
      );
      if (result is String && result.isNotEmpty && mounted) {
        setState(() => _errorMessage = result);
      }
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _successMessage = null;
    });

    final endpoint = '/api/auth/login';
    final uri = Uri.parse('${widget.backendBaseUrl}$endpoint');

    try {
      final Map<String, dynamic> payload = {
              'identifier': identifierOrUsername,
              'username': identifierOrUsername,
              'password': password,
            };

      final response = await BackendHttpClient.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Accept-Language': _isJapanese ? 'ja' : 'en',
        },
        body: jsonEncode(payload),
      );
      Map<String, dynamic> data = {};
      if (response.body.isNotEmpty) {
        try {
          final decoded = jsonDecode(response.body);
          if (decoded is Map<String, dynamic>) {
            data = decoded;
          }
        } catch (_) {}
      }
      if (response.statusCode == 200 || response.statusCode == 201) {
        final token = data['token'] as String;
        final username = data['username'] as String;
        final settings = UserAppSettings.fromJson(data);

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('auth_token', token);
        await prefs.setString('auth_username', username);
        if (data['userId'] != null) {
          await prefs.setString('auth_userId', data['userId'].toString());
        }
        await settings.saveToCache();

        if (mounted) {
          widget.onLoginSuccess(token, username, settings, _isRegisterMode);
        }
      } else {
        setState(() {
          _errorMessage =
              data['error']?.toString() ??
              (_isJapanese
                  ? 'サーバーエラー (${response.statusCode}) が発生しました。'
                  : 'Server error (${response.statusCode}). Please try again.');
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = _isJapanese
            ? '通信エラーが発生しました。接続を確認して再試行してください。'
            : 'Network error. Please check your connection and try again.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }

  }

  Future<void> _showForgotPasswordModal() async {
    final emailCtrl = TextEditingController();
    final resetTokenCtrl = TextEditingController();
    bool stepTwo = false;
    bool sending = false;
    String? modalError;
    String? modalInfo;

    final palette = AppThemePalette.of(context);
    final appleRed = palette.accent;
    final appleGroupedBg = palette.groupedBackground;
    final appleSecondaryLabel = palette.secondaryText;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 400),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          Future<void> requestResetCode() async {
            final emailText = emailCtrl.text.trim();
            if (emailText.isEmpty) {
              setModalState(() {
                modalError = _isJapanese
                    ? 'メールアドレスを入力してください。'
                    : 'Please enter your email address.';
              });
              return;
            }
            if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(emailText)) {
              setModalState(() {
                modalError = _isJapanese
                    ? '有効なメールアドレスを入力してください。'
                    : 'Please enter a valid email address.';
              });
              return;
            }
            setModalState(() {
              sending = true;
              modalError = null;
            });
            try {
              final res = await BackendHttpClient.post(
                Uri.parse('${widget.backendBaseUrl}/api/auth/forgot-password'),
                headers: {
                  'Content-Type': 'application/json',
                  'Accept-Language': _isJapanese ? 'ja' : 'en',
                },
                body: jsonEncode({'email': emailText}),
              );
              final Map<String, dynamic> body = res.body.isNotEmpty
                  ? jsonDecode(res.body) as Map<String, dynamic>
                  : {};
              if (res.statusCode == 200) {
                setModalState(() {
                  resetTokenCtrl.clear();
                  stepTwo = true;
                  modalInfo = _isJapanese
                      ? 'アカウントが存在する場合、6桁の確認コードをメールで送信します（有効期限15分・3回誤入力で無効化）。受信トレイと迷惑メールフォルダをご確認ください。'
                      : 'If an account exists for this address, a 6-digit reset code will be emailed (valid 15 min; invalidated after 3 failed attempts). Check your inbox and Spam/Junk folder.';
                });
              } else {
                setModalState(() {
                  modalError = res.statusCode >= 500
                      ? (_isJapanese
                            ? 'リセットメールを送信できませんでした。時間をおいて再度お試しください。'
                            : 'The reset email could not be sent. Please try again later.')
                      : body['error']?.toString() ??
                            (_isJapanese
                                ? '有効なメールアドレスを入力してください。'
                                : 'Please enter a valid email address.');
                });
              }
            } catch (_) {
              setModalState(() {
                modalError = _isJapanese
                    ? '通信エラーが発生しました。'
                    : 'Network error. Please try again.';
              });
            } finally {
              setModalState(() => sending = false);
            }
          }

          Future<void> submitNewPassword() async {
            final code = resetTokenCtrl.text.trim();
            if (!RegExp(r'^\d{6}$').hasMatch(code)) {
              setModalState(() {
                modalError = _isJapanese
                    ? '6桁の数字コードを入力してください。'
                    : 'Enter the 6-digit numeric code.';
              });
              return;
            }
            setModalState(() {
              sending = true;
              modalError = null;
            });
            try {
              final res = await BackendHttpClient.post(
                Uri.parse('${widget.backendBaseUrl}/api/auth/verify-reset-code'),
                headers: {
                  'Content-Type': 'application/json',
                  'Accept-Language': _isJapanese ? 'ja' : 'en',
                },
                body: jsonEncode({
                  'email': emailCtrl.text.trim(),
                  'resetToken': code,
                }),
              );
              final Map<String, dynamic> body = res.body.isNotEmpty
                  ? jsonDecode(res.body) as Map<String, dynamic>
                  : {};
              if (res.statusCode == 200) {
                final grant = body['resetGrantToken']?.toString();
                if (grant == null || grant.isEmpty) return;
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  await Navigator.push(
                    context,
                    CupertinoPageRoute<void>(
                      builder: (_) => _ResetPasswordPage(
                        backendBaseUrl: widget.backendBaseUrl,
                        resetGrantToken: grant,
                        isJapanese: _isJapanese,
                      ),
                    ),
                  );
                }
              } else {
                setModalState(() {
                  modalError = res.statusCode == 429
                      ? (_isJapanese
                            ? '試行回数が多すぎます。しばらくしてから再試行してください。'
                            : 'Too many attempts. Please try again later.')
                      : res.statusCode == 400
                      ? (_isJapanese
                            ? 'コードが無効・期限切れ、または3回誤入力されたため無効化されています。コードを再送信してください。'
                            : 'Invalid, expired, or invalidated reset code (3 failed attempts). Please request a new code.')
                      : body['error']?.toString() ??
                            (_isJapanese
                                ? 'コードが無効または期限切れです。'
                                : 'Invalid or expired reset code.');
                });
              }
            } catch (_) {
              setModalState(() {
                modalError = _isJapanese
                    ? '通信エラーが発生しました。'
                    : 'Network error. Please try again.';
              });
            } finally {
              setModalState(() => sending = false);
            }
          }

          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              child: Container(
                color: appleGroupedBg,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFC7C7CC),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        CupertinoButton(
                          padding: EdgeInsets.zero,
                          onPressed: () => Navigator.pop(ctx),
                          child: Text(
                            _isJapanese ? 'キャンセル' : 'Cancel',
                            style: TextStyle(color: appleRed, fontSize: 15),
                          ),
                        ),
                        Text(
                          _isJapanese ? 'パスワード再設定' : 'Reset Password',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 60),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      stepTwo
                          ? (modalInfo ?? '')
                          : (_isJapanese
                                ? '登録済みのメールアドレスを入力してください。'
                                : 'Enter your registered email address.'),
                      style: TextStyle(
                        fontSize: 13,
                        color: appleSecondaryLabel,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    if (!stepTwo)
                      Container(
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 4,
                          ),
                          child: TextField(
                            controller: emailCtrl,
                            enabled: !sending,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            style: TextStyle(color: palette.text, fontSize: 16),
                            cursorColor: palette.accent,
                            decoration: InputDecoration(
                              hintText: _isJapanese
                                  ? 'メールアドレス'
                                  : 'Email address',
                              hintStyle: TextStyle(
                                color: palette.secondaryText,
                              ),
                              border: InputBorder.none,
                            ),
                          ),
                        ),
                      )
                    else
                      Column(
                        children: [
                          Text(
                            _isJapanese
                                ? '6桁の確認コード'
                                : '6-digit verification code',
                            style: TextStyle(
                              fontSize: 12,
                              color: appleSecondaryLabel,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          _ResetCodeBoxes(
                            controller: resetTokenCtrl,
                            enabled: !sending,
                            palette: palette,
                            semanticLabel: _isJapanese
                                ? '6桁の確認コード'
                                : '6-digit verification code',
                            onChanged: (_) => setModalState(() {}),
                          ),
                        ],
                      ),
                    if (modalError != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        modalError!,
                        style: TextStyle(color: appleRed, fontSize: 13),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 18),
                    CupertinoButton(
                      color: appleRed,
                      borderRadius: BorderRadius.circular(12),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      onPressed: sending
                          ? null
                          : (stepTwo ? submitNewPassword : requestResetCode),
                      child: sending
                          ? CupertinoActivityIndicator(color: palette.onAccent)
                          : Text(
                              stepTwo
                                  ? (_isJapanese
                                    ? 'コードを確認'
                                    : 'Verify Code')
                                  : (_isJapanese ? '次へ' : 'Continue'),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: palette.onAccent,
                              ),
                            ),
                    ),
                    if (stepTwo)
                      CupertinoButton(
                        padding: const EdgeInsets.only(top: 10),
                        onPressed: sending ? null : requestResetCode,
                        child: Text(
                          _isJapanese ? 'コードを再送信' : 'Resend Code',
                          style: TextStyle(
                            color: appleRed,
                            fontSize: 14,
                          ),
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
    emailCtrl.dispose();
    resetTokenCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppThemePalette.of(context);
    final appleRed = palette.accent;
    final appleGroupedBg = palette.groupedBackground;
    final appleHairline = palette.hairline;
    final appleSecondaryLabel = palette.secondaryText;

    return Scaffold(
      backgroundColor: appleGroupedBg,
      body: AbsorbPointer(
        absorbing: _isSubmitting,
        child: SafeArea(
          child: Stack(
            children: [
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 60, 20, 20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Custom Schedule App Badge (Non-Apple Calendar Icon)
                        Center(
                          child: Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [appleRed, appleRed.withOpacity(0.72)],
                              ),
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [
                                BoxShadow(
                                  color: appleRed.withOpacity(0.28),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Icon(
                              Icons.event_available_rounded,
                              size: 38,
                              color: palette.onAccent,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _isRegisterMode
                              ? (_isJapanese ? 'アカウント作成' : 'Create Account')
                              : 'My Manager',
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.5,
                            color: palette.text,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _isRegisterMode
                              ? (_isJapanese
                                    ? 'アカウントを作成して予定を同期します'
                                    : 'Create an account to sync your calendar')
                              : (_isJapanese
                                    ? 'ログインしてスケジュールを確認'
                                    : 'Sign in to access your schedule'),
                          style: TextStyle(
                            fontSize: 14,
                            color: appleSecondaryLabel,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 24),
                        CupertinoSlidingSegmentedControl<bool>(
                          groupValue: _isRegisterMode,
                          children: {
                            false: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              child: Text(
                                _isJapanese ? 'ログイン' : 'Sign In',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            true: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              child: Text(
                                _isJapanese ? '新規登録' : 'Create Account',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          },
                          onValueChanged: (val) {
                            if (val != null) {
                              setState(() {
                                _isRegisterMode = val;
                                _errorMessage = null;
                                _successMessage = null;
                                _passwordController.clear();
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 18),
                        // Grouped Input Card
                        Container(
                          decoration: BoxDecoration(
                            color: palette.surface,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: TextField(
                                  controller: _usernameController,
                                  enabled: !_isSubmitting,
                                  onChanged: (_) => setState(() {}),
                                  keyboardType: _isRegisterMode
                                      ? TextInputType.text
                                      : TextInputType.emailAddress,
                                  style: TextStyle(
                                    color: palette.text,
                                    fontSize: 16,
                                  ),
                                  cursorColor: palette.accent,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    hintText: _isRegisterMode
                                        ? (_isJapanese
                                              ? 'ユーザー名'
                                              : 'Username')
                                        : (_isJapanese
                                              ? 'ユーザー名またはメールアドレス'
                                              : 'Username or Email'),
                                    hintStyle: TextStyle(
                                      color: palette.secondaryText,
                                    ),
                                    border: InputBorder.none,
                                  ),
                                ),
                              ),
                              if (_isRegisterMode)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                                  child: Row(
                                    children: [
                                      Icon(
                                        _usernameController.text.trim().length >= 3
                                            ? Icons.check_circle_outline
                                            : Icons.close,
                                        size: 17,
                                        color: _usernameController.text.trim().length >= 3
                                            ? CupertinoColors.systemGreen
                                            : CupertinoColors.systemRed,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        _isJapanese ? '3文字以上' : 'At least 3 characters',
                                        style: TextStyle(
                                          color: palette.secondaryText,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              Divider(
                                height: 1,
                                thickness: 0.5,
                                indent: 16,
                                endIndent: 16,
                                color: appleHairline,
                              ),
                              const SizedBox(height: 8),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                                child: TextField(
                                  controller: _passwordController,
                                  enabled: !_isSubmitting,
                                  obscureText: _obscurePassword,
                                  onChanged: (_) => setState(() {}),
                                  onSubmitted: (_) => _sumbmitAuth(),
                                  style: TextStyle(
                                    color: palette.text,
                                    fontSize: 16,
                                  ),
                                  cursorColor: palette.accent,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    hintText: _isJapanese
                                        ? 'パスワード'
                                        : 'Password',
                                    hintStyle: TextStyle(
                                      color: palette.secondaryText,
                                    ),
                                    border: InputBorder.none,
                                    suffixIconConstraints: const BoxConstraints(
                                      minWidth: 36,
                                      minHeight: 36,
                                    ),
                                    suffixIcon: IconButton(
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                        minWidth: 36,
                                        minHeight: 36,
                                      ),
                                      icon: Icon(
                                        _obscurePassword
                                            ? CupertinoIcons.eye_slash
                                            : CupertinoIcons.eye,
                                        size: 19,
                                        color: appleSecondaryLabel,
                                      ),
                                      onPressed: () => setState(
                                        () => _obscurePassword =
                                            !_obscurePassword,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              if (_isRegisterMode)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                                  child: Row(
                                    children: [
                                      Icon(
                                        _passwordController.text.length >= 6
                                            ? Icons.check_circle_outline
                                            : Icons.close,
                                        size: 17,
                                        color: _passwordController.text.length >= 6
                                            ? CupertinoColors.systemGreen
                                            : CupertinoColors.systemRed,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        _isJapanese ? '6文字以上' : 'At least 6 characters',
                                        style: TextStyle(
                                          color: palette.secondaryText,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (!_isRegisterMode)
                          Align(
                            alignment: Alignment.centerRight,
                            child: CupertinoButton(
                              padding: const EdgeInsets.only(top: 6, right: 2),
                              minSize: 28,
                              onPressed: _isSubmitting
                                  ? null
                                  : _showForgotPasswordModal,
                              child: Text(
                                _isJapanese
                                    ? 'パスワードをお忘れですか？'
                                    : 'Forgot Password?',
                                style: TextStyle(fontSize: 13, color: appleRed),
                              ),
                            ),
                          ),
                        if (_successMessage != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            _successMessage!,
                            style: TextStyle(
                              color: Color(0xFF34C759),
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            _errorMessage!,
                            style: TextStyle(color: appleRed, fontSize: 13),
                            textAlign: TextAlign.center,
                          ),
                        ],
                        const SizedBox(height: 18),
                        CupertinoButton(
                          color: appleRed,
                          borderRadius: BorderRadius.circular(12),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          onPressed: _isSubmitting ? null : _sumbmitAuth,
                          child: _isSubmitting
                              ? CupertinoActivityIndicator(
                                  color: palette.onAccent,
                                )
                              : Text(
                                  _isRegisterMode
                                      ? (_isJapanese
                                            ? 'アカウント作成'
                                            : 'Create Account')
                                      : (_isJapanese ? 'ログイン' : 'Sign In'),
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: palette.onAccent,
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // Top-Right Language Picker
              Positioned(
                top: 52,
                right: 20,
                child: GestureDetector(
                  onTap: _isSubmitting
                      ? null
                      : () async {
                          final selected = await showCupertinoModalPopup<bool>(
                            context: context,
                            builder: (ctx) => CupertinoActionSheet(
                              title: Text(
                                _isJapanese ? '言語を選択' : 'Select Language',
                              ),
                              actions: [
                                CupertinoActionSheetAction(
                                  onPressed: () => Navigator.of(ctx).pop(false),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Text('English'),
                                      if (!_isJapanese) ...[
                                        const SizedBox(width: 8),
                                        Icon(
                                          CupertinoIcons.checkmark,
                                          size: 17,
                                          color: appleRed,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                CupertinoActionSheetAction(
                                  onPressed: () => Navigator.of(ctx).pop(true),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Text('日本語 (Japanese)'),
                                      if (_isJapanese) ...[
                                        const SizedBox(width: 8),
                                        Icon(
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
                                child: Text(_isJapanese ? 'キャンセル' : 'Cancel'),
                              ),
                            ),
                          );
                          if (selected != null && selected != _isJapanese) {
                            setState(() {
                              _isJapanese = selected;
                              _errorMessage = null;
                            });
                          }
                        },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: appleHairline, width: 0.8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(CupertinoIcons.globe, color: appleRed, size: 17),
                        const SizedBox(width: 6),
                        Text(
                          _isJapanese ? '日本語 (Japanese)' : 'English',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: palette.secondaryText,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          CupertinoIcons.chevron_up_chevron_down,
                          size: 14,
                          color: appleSecondaryLabel,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResetPasswordPage extends StatefulWidget {
  final String backendBaseUrl;
  final String resetGrantToken;
  final bool isJapanese;

  const _ResetPasswordPage({
    required this.backendBaseUrl,
    required this.resetGrantToken,
    required this.isJapanese,
  });

  @override
  State<_ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends State<_ResetPasswordPage> {
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _newPasswordController.addListener(_handlePasswordUpdate);
    _confirmPasswordController.addListener(_handlePasswordUpdate);
  }

  void _handlePasswordUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _newPasswordController.removeListener(_handlePasswordUpdate);
    _confirmPasswordController.removeListener(_handlePasswordUpdate);
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final newPassword = _newPasswordController.text;
    final confirmPassword = _confirmPasswordController.text;
    if (newPassword.length < 6) {
      setState(() => _error = widget.isJapanese
          ? '新しいパスワードは6文字以上で入力してください。'
          : 'New password must be at least 6 characters.');
      return;
    }
    if (newPassword != confirmPassword) {
      setState(() => _error = widget.isJapanese
          ? 'パスワードが一致しません。'
          : 'Passwords do not match.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final response = await BackendHttpClient.post(
        Uri.parse('${widget.backendBaseUrl}/api/auth/reset-password'),
        headers: {
          'Content-Type': 'application/json',
          'Accept-Language': widget.isJapanese ? 'ja' : 'en',
        },
        body: jsonEncode({
          'resetGrantToken': widget.resetGrantToken,
          'newPassword': newPassword,
        }),
      );
      final body = response.body.isNotEmpty
          ? jsonDecode(response.body) as Map<String, dynamic>
          : <String, dynamic>{};
      if (response.statusCode == 200) {
        if (mounted) Navigator.pop(context, true);
      } else {
        setState(() => _error = body['error']?.toString() ??
            (widget.isJapanese
                ? 'パスワードを更新できませんでした。'
                : 'Could not reset password.'));
      }
    } catch (_) {
      setState(() => _error = widget.isJapanese
          ? '通信エラーが発生しました。'
          : 'Network error. Please try again.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppThemePalette.of(context);
    final hasMinLength = _newPasswordController.text.length >= 6;
    final passwordsMatch = _confirmPasswordController.text.isNotEmpty &&
        _newPasswordController.text == _confirmPasswordController.text;
    return Scaffold(
      backgroundColor: palette.groupedBackground,
      appBar: AppBar(
        title: Text(widget.isJapanese ? 'パスワード再設定' : 'Reset Password'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _newPasswordController,
                    enabled: !_submitting,
                    obscureText: _obscureNewPassword,
                    autofillHints: const [AutofillHints.newPassword],
                    style: const TextStyle(fontSize: 16),
                    decoration: InputDecoration(
                      labelText:
                          widget.isJapanese ? '新しいパスワード' : 'New Password',
                      suffixIcon: IconButton(
                        icon: Icon(_obscureNewPassword
                            ? CupertinoIcons.eye_slash
                            : CupertinoIcons.eye),
                        onPressed: () => setState(
                            () => _obscureNewPassword = !_obscureNewPassword),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _confirmPasswordController,
                    enabled: !_submitting,
                    obscureText: _obscureConfirmPassword,
                    autofillHints: const [AutofillHints.newPassword],
                    style: const TextStyle(fontSize: 16),
                    decoration: InputDecoration(
                      labelText: widget.isJapanese
                          ? '新しいパスワード（確認）'
                          : 'Confirm New Password',
                      suffixIcon: IconButton(
                        icon: Icon(_obscureConfirmPassword
                            ? CupertinoIcons.eye_slash
                            : CupertinoIcons.eye),
                        onPressed: () => setState(() =>
                            _obscureConfirmPassword =
                                !_obscureConfirmPassword),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.isJapanese
                        ? 'パスワードの条件'
                        : 'Password requirements',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: palette.secondaryText,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        hasMinLength
                            ? CupertinoIcons.check_mark_circled_solid
                            : CupertinoIcons.circle,
                        size: 16,
                        color: hasMinLength
                            ? const Color(0xFF34C759)
                            : palette.secondaryText,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        widget.isJapanese
                            ? '6文字以上'
                            : 'At least 6 characters',
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        passwordsMatch
                            ? CupertinoIcons.check_mark_circled_solid
                            : CupertinoIcons.circle,
                        size: 16,
                        color: passwordsMatch
                            ? const Color(0xFF34C759)
                            : palette.secondaryText,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        widget.isJapanese
                            ? '確認用パスワードと一致'
                            : 'Matches confirmation password',
                      ),
                    ],
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!,
                        style: TextStyle(color: palette.accent),
                        textAlign: TextAlign.center),
                  ],
                  const SizedBox(height: 18),
                  CupertinoButton(
                    color: palette.accent,
                    onPressed: _submitting ? null : _submit,
                    child: Text(widget.isJapanese
                        ? 'パスワードを再設定'
                        : 'Reset Password'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ResetCodeBoxes extends StatefulWidget {
  final TextEditingController controller;
  final bool enabled;
  final AppThemePalette palette;
  final String semanticLabel;
  final ValueChanged<String>? onChanged;

  const _ResetCodeBoxes({
    required this.controller,
    required this.enabled,
    required this.palette,
    required this.semanticLabel,
    this.onChanged,
  });

  @override
  State<_ResetCodeBoxes> createState() => _ResetCodeBoxesState();
}

class _ResetCodeBoxesState extends State<_ResetCodeBoxes> {
  final FocusNode _focusNode = FocusNode();
  String _lastText = '';

  @override
  void initState() {
    super.initState();
    _lastText = widget.controller.text;
    widget.controller.addListener(_handleUpdate);
    _focusNode.addListener(_handleUpdate);
  }

  @override
  void didUpdateWidget(covariant _ResetCodeBoxes oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleUpdate);
      widget.controller.addListener(_handleUpdate);
      _lastText = widget.controller.text;
    }
  }

  void _handleUpdate() {
    if (!mounted) return;
    setState(() {});
    final text = widget.controller.text;
    if (text != _lastText) {
      _lastText = text;
      widget.onChanged?.call(text);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleUpdate);
    _focusNode.removeListener(_handleUpdate);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = widget.controller.text;
    final activeIndex = code.length >= 6 ? 5 : code.length;

    return Semantics(
      label: widget.semanticLabel,
      textField: true,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Row(
            children: [
              for (var i = 0; i < 6; i++) ...[
                Expanded(
                  child: Container(
                    height: 54,
                    decoration: BoxDecoration(
                      color: widget.palette.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: i < code.length
                            ? (widget.enabled &&
                                    _focusNode.hasFocus &&
                                    i == activeIndex
                                ? widget.palette.accent
                                : widget.palette.secondaryText)
                            : (widget.enabled &&
                                    _focusNode.hasFocus &&
                                    i == activeIndex
                                ? widget.palette.accent
                                : widget.palette.hairline),
                        width: widget.enabled &&
                                _focusNode.hasFocus &&
                                i == activeIndex
                            ? 2.0
                            : 1.0,
                      ),
                    ),
                    child: Center(
                      child: (() {
                        final digit = i < code.length ? code[i] : '';
                        final isFocusedBox = widget.enabled &&
                            _focusNode.hasFocus &&
                            i == activeIndex;
                        if (isFocusedBox && digit.isEmpty) {
                          return Container(
                            width: 2,
                            height: 22,
                            color: widget.palette.accent,
                          );
                        }
                        return Text(
                          digit,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w600,
                            color: widget.palette.text,
                          ),
                        );
                      })(),
                    ),
                  ),
                ),
                if (i < 5) const SizedBox(width: 8),
              ],
            ],
          ),
          Positioned.fill(
            child: Theme(
              data: Theme.of(context).copyWith(
                hoverColor: Colors.transparent,
                focusColor: Colors.transparent,
                splashColor: Colors.transparent,
                highlightColor: Colors.transparent,
                textSelectionTheme: const TextSelectionThemeData(
                  cursorColor: Colors.transparent,
                  selectionColor: Colors.transparent,
                  selectionHandleColor: Colors.transparent,
                ),
              ),
              child: TextField(
                controller: widget.controller,
                focusNode: _focusNode,
                enabled: widget.enabled,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  signed: false,
                  decimal: false,
                ),
                textInputAction: TextInputAction.done,
                maxLength: 6,
                autocorrect: false,
                enableSuggestions: false,
                enableInteractiveSelection: true,
                showCursor: false,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                style: const TextStyle(
                  color: Colors.transparent,
                  fontSize: 16,
                  height: 1.0,
                ),
                cursorColor: Colors.transparent,
                decoration: const InputDecoration(
                  filled: false,
                  fillColor: Colors.transparent,
                  hoverColor: Colors.transparent,
                  focusColor: Colors.transparent,
                  counterText: '',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  focusedErrorBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
