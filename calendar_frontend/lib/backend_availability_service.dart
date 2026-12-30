import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'trial_mode_service.dart';
import 'network_status_stub.dart'
    if (dart.library.js_interop) 'network_status_web.dart';

enum BackendAvailabilityStatus {
  available,
  offline,
  transient,
  coldStart,
  limitReached,
  unavailable,
}

class BackendAvailabilityService {
  BackendAvailabilityService._();

  static final BackendAvailabilityService instance =
      BackendAvailabilityService._();

  final ValueNotifier<bool> isDbUnavailable = ValueNotifier<bool>(false);
  final ValueNotifier<bool> isCheckingDbStatus = ValueNotifier<bool>(false);
  final ValueNotifier<bool> isTrialModeActive = ValueNotifier<bool>(false);
  final ValueNotifier<String?> activeUserLanguage =
      ValueNotifier<String?>(null);
  final ValueNotifier<bool> lastCheckFailed = ValueNotifier<bool>(false);
  final ValueNotifier<BackendAvailabilityStatus> status =
      ValueNotifier<BackendAvailabilityStatus>(
        BackendAvailabilityStatus.available,
      );
  final ValueNotifier<int> secondsUntilAutoCheck =
      ValueNotifier<int>(30);

  String? backendBaseUrl;
  VoidCallback? onEnterTrial;
  Future<void> Function()? onRecovered;
  VoidCallback? onTransient;

  Timer? _autoCheckTimer;
  Timer? _countdownTimer;
  int _consecutiveNetworkFailures = 0;

  bool isDbComputeLimitResponse(http.Response response) {
    if (response.statusCode != 503 && response.statusCode != 429) return false;
    try {
      final decoded = jsonDecode(response.body);
      return decoded is Map &&
          (decoded['code'] == 'SERVICE_LIMIT_REACHED' ||
              decoded['code'] == 'DB_COMPUTE_LIMIT');
    } catch (_) {
      return false;
    }
  }

  bool get isLocked =>
      status.value == BackendAvailabilityStatus.offline ||
      status.value == BackendAvailabilityStatus.coldStart ||
      status.value == BackendAvailabilityStatus.limitReached ||
      status.value == BackendAvailabilityStatus.unavailable;

  bool get isJa => activeUserLanguage.value == 'ja';

  void _setStatus(BackendAvailabilityStatus next) {
    status.value = next;
    isDbUnavailable.value =
        next != BackendAvailabilityStatus.available &&
        next != BackendAvailabilityStatus.transient;
    if (isLocked &&
        !isTrialModeActive.value &&
        !TrialModeService().isTrialMode) {
      _startAutoCheckTimer();
    } else {
      _cancelTimers();
    }
  }

  void enterTrialMode() {
    isTrialModeActive.value = true;
    _cancelTimers();
    onEnterTrial?.call();
  }

  Future<void> exitTrialMode() async {
    TrialModeService().exitTrial();
    isTrialModeActive.value = false;
    await checkDbStatus(allowLockOnFailure: true);
  }

  void dispose() {
    _cancelTimers();
  }

  void _cancelTimers() {
    _autoCheckTimer?.cancel();
    _countdownTimer?.cancel();
    _autoCheckTimer = null;
    _countdownTimer = null;
  }

  void _resetCountdown() {
    secondsUntilAutoCheck.value = 30;
  }

  void _startAutoCheckTimer() {
    _autoCheckTimer?.cancel();
    _countdownTimer?.cancel();
    _resetCountdown();
    _countdownTimer =
        Timer.periodic(const Duration(seconds: 1), (_) {
      if (secondsUntilAutoCheck.value > 0) {
        secondsUntilAutoCheck.value--;
      }
    });
    _autoCheckTimer =
        Timer.periodic(const Duration(seconds: 30), (_) {
      if (isLocked &&
          !isTrialModeActive.value &&
          !TrialModeService().isTrialMode) {
        unawaited(checkDbStatus(allowLockOnFailure: true));
      }
      _resetCountdown();
    });
  }

  void manualRetryStarted() {
    _resetCountdown();
  }

  bool _matchesBackend(Uri uri) {
    final base = backendBaseUrl;
    if (base == null || base.isEmpty) return false;
    final baseUri = Uri.parse(base);
    if (uri.scheme != baseUri.scheme || uri.host != baseUri.host) return false;
    if (uri.port != baseUri.port) return false;
    final basePath = baseUri.path.endsWith('/')
        ? baseUri.path.substring(0, baseUri.path.length - 1)
        : baseUri.path;
    return uri.path == basePath ||
        (basePath.isEmpty
            ? uri.path.startsWith('/')
            : uri.path.startsWith('$basePath/'));
  }

  Future<bool> checkDbStatus({bool allowLockOnFailure = false}) async {
    if (isCheckingDbStatus.value) return false;
    final baseUrl = backendBaseUrl;
    if (baseUrl == null || baseUrl.isEmpty) return false;
    manualRetryStarted();
    if (!isBrowserOnline()) {
      _setStatus(BackendAvailabilityStatus.offline);
      lastCheckFailed.value = true;
      return false;
    }
    isCheckingDbStatus.value = true;
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/api/db-status'))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        lastCheckFailed.value = false;
        _consecutiveNetworkFailures = 0;
        _setStatus(BackendAvailabilityStatus.available);
        await onRecovered?.call();
        return true;
      }
      if (allowLockOnFailure || isLocked) {
        final code = _responseCode(response);
        if (response.statusCode == 429 ||
            code == 'SERVICE_LIMIT_REACHED' ||
            code == 'DB_COMPUTE_LIMIT') {
          _setStatus(BackendAvailabilityStatus.limitReached);
        } else {
          _setStatus(BackendAvailabilityStatus.unavailable);
        }
        lastCheckFailed.value = true;
      }
      return false;
    } catch (_) {
      if (!isBrowserOnline()) {
        _setStatus(BackendAvailabilityStatus.offline);
      } else if (allowLockOnFailure || isLocked) {
        await _probeHealthAfterNetworkFailure();
      }
      lastCheckFailed.value = true;
      return false;
    } finally {
      isCheckingDbStatus.value = false;
    }
  }

  bool _shouldDetect(Uri uri) {
    if (isTrialModeActive.value || TrialModeService().isTrialMode) return false;
    if (!_matchesBackend(uri)) return false;
    if (uri.path.endsWith('/api/health') ||
        uri.path.endsWith('/api/db-status')) {
      return false;
    }
    if (uri.path.startsWith('/api/holidays') ||
        uri.path.startsWith('/api/push') ||
        uri.path.startsWith('/api/inquiries') ||
        uri.path.startsWith('/api/owner/inquiries') ||
        uri.path.startsWith('/api/security-alerts') ||
        uri.path.contains('triage')) {
      return false;
    }
    return true;
  }

  void _handleResponse(Uri uri, http.Response response) {
    if (!_shouldDetect(uri)) return;
    final code = _responseCode(response);
    if (_isTier2Code(code)) return;

    if (response.statusCode == 429 ||
        code == 'SERVICE_LIMIT_REACHED' ||
        code == 'DB_COMPUTE_LIMIT') {
      lastCheckFailed.value = true;
      _consecutiveNetworkFailures = 0;
      _setStatus(BackendAvailabilityStatus.limitReached);
    } else if (code == 'SERVICE_UNAVAILABLE' ||
        response.statusCode == 502 ||
        response.statusCode == 503 ||
        response.statusCode == 504) {
      lastCheckFailed.value = true;
      _consecutiveNetworkFailures = 0;
      _setStatus(BackendAvailabilityStatus.unavailable);
    }
  }

  String? _responseCode(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['code'] is String) {
        return decoded['code'] as String;
      }
    } catch (_) {}
    return null;
  }

  bool _isTier2Code(String? code) {
    if (code == null) return false;
    final upper = code.toUpperCase();
    return upper.contains('EMAIL') ||
        upper.contains('HOLIDAY') ||
        upper.contains('PUSH') ||
        upper.contains('INQUIRY') ||
        upper.contains('TRIAGE');
  }

  Future<void> _probeHealthAfterNetworkFailure() async {
    final baseUrl = backendBaseUrl;
    if (baseUrl == null || baseUrl.isEmpty) return;
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/api/health'))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        _consecutiveNetworkFailures = 0;
        _setStatus(BackendAvailabilityStatus.transient);
        onTransient?.call();
        lastCheckFailed.value = false;
        return;
      }
      _consecutiveNetworkFailures++;
      final code = _responseCode(response);
      if (_consecutiveNetworkFailures >= 2) {
        if (response.statusCode == 429 ||
            code == 'SERVICE_LIMIT_REACHED' ||
            code == 'DB_COMPUTE_LIMIT') {
          _setStatus(BackendAvailabilityStatus.limitReached);
        } else {
          _setStatus(BackendAvailabilityStatus.unavailable);
        }
      } else {
        _setStatus(BackendAvailabilityStatus.coldStart);
      }
    } catch (_) {
      _consecutiveNetworkFailures++;
      if (_consecutiveNetworkFailures >= 2) {
        _setStatus(BackendAvailabilityStatus.unavailable);
      } else {
        _setStatus(BackendAvailabilityStatus.coldStart);
      }
    }
  }

  void handleHttpResponse(Uri uri, http.Response response) {
    _handleResponse(uri, response);
  }

  Future<void> _handleError(Uri uri) async {
    if (!_shouldDetect(uri)) return;
    if (!isBrowserOnline()) {
      _setStatus(BackendAvailabilityStatus.offline);
    } else {
      await _probeHealthAfterNetworkFailure();
    }
  }
}

class BackendHttpClient {
  static Future<http.Response> get(
    Uri url, {
    Map<String, String>? headers,
    Duration? timeout,
  }) async {
    final future = http.get(url, headers: headers);
    try {
      final response =
          timeout == null ? await future : await future.timeout(timeout);
      BackendAvailabilityService.instance._handleResponse(url, response);
      return response;
    } catch (error) {
      await BackendAvailabilityService.instance._handleError(url);
      rethrow;
    }
  }

  static Future<http.Response> post(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    Duration? timeout,
  }) async {
    final future =
        http.post(url, headers: headers, body: body, encoding: encoding);
    try {
      final response =
          timeout == null ? await future : await future.timeout(timeout);
      BackendAvailabilityService.instance._handleResponse(url, response);
      return response;
    } catch (error) {
      await BackendAvailabilityService.instance._handleError(url);
      rethrow;
    }
  }

  static Future<http.Response> put(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    Duration? timeout,
  }) async {
    final future =
        http.put(url, headers: headers, body: body, encoding: encoding);
    try {
      final response =
          timeout == null ? await future : await future.timeout(timeout);
      BackendAvailabilityService.instance._handleResponse(url, response);
      return response;
    } catch (error) {
      await BackendAvailabilityService.instance._handleError(url);
      rethrow;
    }
  }

  static Future<http.Response> patch(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    Duration? timeout,
  }) async {
    final future =
        http.patch(url, headers: headers, body: body, encoding: encoding);
    try {
      final response =
          timeout == null ? await future : await future.timeout(timeout);
      BackendAvailabilityService.instance._handleResponse(url, response);
      return response;
    } catch (error) {
      await BackendAvailabilityService.instance._handleError(url);
      rethrow;
    }
  }

  static Future<http.Response> delete(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
    Encoding? encoding,
    Duration? timeout,
  }) async {
    final future =
        http.delete(url, headers: headers, body: body, encoding: encoding);
    try {
      final response =
          timeout == null ? await future : await future.timeout(timeout);
      BackendAvailabilityService.instance._handleResponse(url, response);
      return response;
    } catch (error) {
      await BackendAvailabilityService.instance._handleError(url);
      rethrow;
    }
  }
}
