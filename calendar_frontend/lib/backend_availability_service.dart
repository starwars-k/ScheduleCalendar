import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'trial_mode_service.dart';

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

  String? backendBaseUrl;
  VoidCallback? onEnterTrial;
  Future<void> Function()? onRecovered;

  bool _isConfirmingOutage = false;

  bool isDbComputeLimitResponse(http.Response response) {
    if (response.statusCode != 503) return false;
    try {
      final decoded = jsonDecode(response.body);
      return decoded is Map && decoded['code'] == 'DB_COMPUTE_LIMIT';
    } catch (_) {
      return false;
    }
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
    isCheckingDbStatus.value = true;
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/api/db-status'))
          .timeout(const Duration(seconds: 40));
      if (response.statusCode == 200) {
        lastCheckFailed.value = false;
        isDbUnavailable.value = false;
        await onRecovered?.call();
        return true;
      }
      if (isDbUnavailable.value || allowLockOnFailure) {
        isDbUnavailable.value = true;
        lastCheckFailed.value = true;
      }
      return false;
    } catch (_) {
      if (isDbUnavailable.value || allowLockOnFailure) {
        isDbUnavailable.value = true;
        lastCheckFailed.value = true;
      }
      return false;
    } finally {
      isCheckingDbStatus.value = false;
    }
  }

  Future<void> _confirmOutageInBackground(String baseUrl) async {
    if (isTrialModeActive.value ||
        TrialModeService().isTrialMode ||
        isDbUnavailable.value ||
        _isConfirmingOutage ||
        isCheckingDbStatus.value) {
      return;
    }
    _isConfirmingOutage = true;
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/api/db-status'))
          .timeout(const Duration(seconds: 40));
      if (response.statusCode != 200) {
        lastCheckFailed.value = false;
        isDbUnavailable.value = true;
      }
    } catch (_) {
      lastCheckFailed.value = false;
      isDbUnavailable.value = true;
    } finally {
      _isConfirmingOutage = false;
    }
  }

  bool _shouldDetect(Uri uri) {
    if (isTrialModeActive.value || TrialModeService().isTrialMode) return false;
    if (!_matchesBackend(uri)) return false;
    if (uri.path.endsWith('/api/health') ||
        uri.path.endsWith('/api/db-status')) {
      return false;
    }
    return true;
  }

  void _handleResponse(Uri uri, http.Response response) {
    if (!_shouldDetect(uri)) return;
    if (isDbComputeLimitResponse(response)) {
      if (!isDbUnavailable.value) {
        lastCheckFailed.value = false;
      }
      isDbUnavailable.value = true;
    } else if (response.statusCode == 502 ||
        response.statusCode == 503 ||
        response.statusCode == 504) {
      unawaited(_confirmOutageInBackground(backendBaseUrl!));
    }
  }

  Future<void> _handleError(Uri uri) async {
    if (_shouldDetect(uri) && backendBaseUrl != null) {
      unawaited(_confirmOutageInBackground(backendBaseUrl!));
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
