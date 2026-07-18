import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

import '../config/bdapps_config.dart';
import '../models/subscription_status.dart';
import '../utils/api_retry.dart';
import '../utils/logger.dart';
import '../utils/phone_number.dart' as phone;

/// Quiz App BD — bdapps PHP-backend client.
///
/// Talks to the hosted PHP façade at [BdAppsConfig.baseUrl]. The PHP
/// endpoints (`send_otp.php`, `verify_otp.php`, `subscribe.php`,
/// `unsubscribe.php`, `check_subscription.php`) live on the user's
/// hPanel and internally proxy to the official bdapps Subscription API.
///
/// **Critical contract**: this client NEVER re-writes server responses.
/// Every error code returned by the bdapps server is forwarded verbatim
/// to the calling provider. The provider is the only place that decides
/// what to do next; the service never invents a "synthetic success" or
/// asserts a subscription status from a substring of the message text.
class BdAppsService {
  BdAppsService({Dio? dio, BdAppsConfig? config})
    : _dio = dio ?? _buildDio(config ?? BdAppsConfig.instance);

  final Dio _dio;

  static Dio _buildDio(BdAppsConfig cfg) {
    final dio = Dio(
      BaseOptions(
        baseUrl: cfg.baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 15),
        headers: const {
          'Content-Type': 'application/json;charset=utf-8',
          'Accept': 'application/json;charset=utf-8',
        },
        // PHP returns HTTP 200 even for application-level errors, so we
        // never throw on 4xx; the body parser inspects statusCode instead.
        validateStatus: (status) => status != null && status < 500,
      ),
    );
    if (kDebugMode) {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            AppLogger.debug('bdapps → ${options.method} ${options.uri}');
            handler.next(options);
          },
          onResponse: (response, handler) {
            AppLogger.debug(
              'bdapps ← ${response.statusCode} '
              '${redactSecrets(response.data.toString())}',
            );
            handler.next(response);
          },
          onError: (e, handler) {
            AppLogger.warn(
              'bdapps ⚠ ${e.type} ${redactSecrets(e.message ?? '')}',
            );
            handler.next(e);
          },
        ),
      );
    }
    return dio;
  }

  /// POST /send_otp.php — start the OTP challenge.
  ///
  /// PHP request body: `{ "user_mobile": "01XXXXXXXXX" }`.
  ///
  /// Server returns one of:
  ///   * S1000 + `referenceNo` → real OTP challenge; client should
  ///     collect and verify.
  ///   * E1351 ("user already registered") → no OTP is sent; the user
  ///     must call `getSubscriptionStatus` to learn whether they are
  ///     truly subscribed. We surface this as an [BdAppsException]
  ///     (`otpAlreadyRegistered`) — the provider decides what to do.
  ///   * Any other non-S1000 code → also surfaced as an exception.
  Future<OtpRequestResponse> requestOtp({required String subscriberId}) async {
    return retryWithBackoff<OtpRequestResponse>(() async {
      try {
        final response = await _dio.post<dynamic>(
          'send_otp.php',
          data: <String, dynamic>{'user_mobile': _cleanMsisdn(subscriberId)},
        );
        return _parseOtpRequest(response);
      } on DioException catch (e) {
        throw _mapDioError(e);
      }
    }, label: 'send_otp');
  }

  /// POST /verify_otp.php — confirm the OTP and obtain the masked
  /// subscriberId.
  ///
  /// PHP request body: `{ "referenceNo": "...", "otp": "123456" }`.
  ///
  /// On success the server itself registers the subscription for
  /// whitelisted numbers — no follow-up `POST /subscribe.php` is needed.
  Future<OtpVerifyResponse> verifyOtp({
    required String referenceNo,
    required String otp,
  }) async {
    return retryWithBackoff<OtpVerifyResponse>(() async {
      try {
        final response = await _dio.post<dynamic>(
          'verify_otp.php',
          data: <String, dynamic>{'referenceNo': referenceNo, 'otp': otp},
        );
        return _parseOtpVerify(response);
      } on DioException catch (e) {
        throw _mapDioError(e);
      }
    }, label: 'verify_otp');
  }

  /// POST /subscribe.php — explicit subscribe call. **Not used by the
  /// normal flow** — `verifyOtp()` already activates the subscription.
  ///
  /// Kept here only as a safety hatch in case the operator ever changes
  /// the flow back to a "OTP then explicit subscribe" two-step model.
  Future<SubscriptionResponse> subscribe({required String subscriberId}) async {
    return retryWithBackoff<SubscriptionResponse>(() async {
      try {
        final response = await _dio.post<dynamic>(
          'subscribe.php',
          data: <String, dynamic>{
            'subscriberId': _formatSubscriberId(subscriberId),
          },
        );
        return _parseSubscriptionResponse(response);
      } on DioException catch (e) {
        throw _mapDioError(e);
      }
    }, label: 'subscribe');
  }

  /// Unsubscribe — `POST /unsubscribe.php` (`action=0`).
  ///
  /// Accepts either a masked `tel:...` subscriberId returned from
  /// `verifyOtp` or a raw Bangladeshi mobile number.
  Future<SubscriptionResponse> unsubscribe({
    required String subscriberId,
  }) async {
    return retryWithBackoff<SubscriptionResponse>(() async {
      try {
        final id = _formatSubscriberId(subscriberId);
        final isTel = id.startsWith('tel:');
        final response = await _dio.post<dynamic>(
          'unsubscribe.php',
          data: <String, dynamic>{
            if (isTel)
              'subscriberId': id
            else
              'user_mobile': _cleanMsisdn(subscriberId),
          },
        );
        return _parseSubscriptionResponse(response);
      } on DioException catch (e) {
        throw _mapDioError(e);
      }
    }, label: 'unsubscribe');
  }

  /// Lookup current status — `POST /check_subscription.php`.
  ///
  /// PHP request body accepts either a masked subscriberId
  /// (`tel:8801XXXXXXXXX`) or a raw Bangladeshi MSISDN.
  ///
  /// The result is the **single source of truth** for whether the user
  /// is subscribed. We pass the server response through unchanged — no
  /// synthetic-state rewriting here either.
  Future<SubscriberStatusResponse> getSubscriptionStatus({
    required String subscriberId,
  }) async {
    return retryWithBackoff<SubscriberStatusResponse>(() async {
      try {
        final id = _formatSubscriberId(subscriberId);
        final isTel = id.startsWith('tel:');
        final response = await _dio.post<dynamic>(
          'check_subscription.php',
          data: <String, dynamic>{
            if (isTel)
              'subscriberId': id
            else
              'user_mobile': _cleanMsisdn(subscriberId),
          },
        );
        return _parseSubscriberStatus(response);
      } on DioException catch (e) {
        throw _mapDioError(e);
      }
    }, label: 'check_subscription');
  }

  // ---------------------------------------------------------------------------
  // Response parsing — pure pass-through. Status codes and details are
  // passed through unchanged. The provider interprets them.
  // ---------------------------------------------------------------------------

  OtpRequestResponse _parseOtpRequest(Response<dynamic> response) {
    final body = _bodyAsMap(response.data);
    if (body == null) {
      throw BdAppsException(
        statusCode: 'HTTP_${response.statusCode ?? 0}',
        statusDetail: 'Empty response body from send_otp',
        kind: BdAppsErrorKind.http,
      );
    }
    final parsed = OtpRequestResponse.fromJson(body);
    if (!parsed.isSuccess) {
      throw BdAppsException(
        statusCode: parsed.statusCode,
        statusDetail: parsed.statusDetail,
        kind: BdAppsErrorKind.server,
      );
    }
    return parsed;
  }

  OtpVerifyResponse _parseOtpVerify(Response<dynamic> response) {
    final body = _bodyAsMap(response.data);
    if (body == null) {
      throw BdAppsException(
        statusCode: 'HTTP_${response.statusCode ?? 0}',
        statusDetail: 'Empty response body from verify_otp',
        kind: BdAppsErrorKind.http,
      );
    }
    final parsed = OtpVerifyResponse.fromJson(body);
    if (!parsed.isSuccess) {
      throw BdAppsException(
        statusCode: parsed.statusCode,
        statusDetail: parsed.statusDetail,
        kind: BdAppsErrorKind.server,
      );
    }
    return parsed;
  }

  SubscriptionResponse _parseSubscriptionResponse(Response<dynamic> response) {
    final body = _bodyAsMap(response.data);
    if (body == null) {
      throw BdAppsException(
        statusCode: 'HTTP_${response.statusCode ?? 0}',
        statusDetail: 'Empty response body from subscribe/unsubscribe',
        kind: BdAppsErrorKind.http,
      );
    }
    final parsed = SubscriptionResponse.fromJson(body);
    if (!parsed.isSuccess) {
      throw BdAppsException(
        statusCode: parsed.statusCode,
        statusDetail: parsed.statusDetail,
        kind: BdAppsErrorKind.server,
      );
    }
    return parsed;
  }

  SubscriberStatusResponse _parseSubscriberStatus(Response<dynamic> response) {
    final body = _bodyAsMap(response.data);
    if (body == null) {
      throw BdAppsException(
        statusCode: 'HTTP_${response.statusCode ?? 0}',
        statusDetail: 'Empty response body from check_subscription',
        kind: BdAppsErrorKind.http,
      );
    }
    final parsed = SubscriberStatusResponse.fromJson(body);
    if (!parsed.isSuccess) {
      throw BdAppsException(
        statusCode: parsed.statusCode,
        statusDetail: parsed.statusDetail,
        kind: BdAppsErrorKind.server,
      );
    }
    return parsed;
  }

  BdAppsException _mapDioError(DioException e) {
    final code = e.response?.statusCode;
    final body = _bodyAsMap(e.response?.data);
    final serverStatus = body?['statusCode']?.toString();
    final serverDetail = body?['statusDetail']?.toString();

    if (serverStatus != null) {
      return BdAppsException(
        statusCode: serverStatus,
        statusDetail: serverDetail ?? e.message ?? 'Server error',
        kind: BdAppsErrorKind.server,
      );
    }
    return BdAppsException(
      statusCode: 'HTTP_${code ?? 0}',
      statusDetail: e.message ?? 'Network error',
      kind: BdAppsErrorKind.http,
    );
  }

  /// Strip a Bangladeshi mobile number down to the canonical `01X…` form.
  /// The PHP backend will accept this directly in `user_mobile`.
  String _cleanMsisdn(String raw) {
    final local = phone.normalizeToLocal01(raw);
    if (local != null) return local;
    // Fallback to digits-only; the PHP endpoint will validate.
    return raw.replaceAll(RegExp(r'[^0-9]'), '');
  }

  /// Normalise phone numbers to the `tel:<msisdn>` format used by the
  /// PHP backend for already-masked IDs. Already-prefixed input is passed
  /// through; plain BD mobile numbers are reformatted.
  ///
  /// **CRITICAL — never collapse `01…` → `tel:88…`**. The previous
  /// implementation did `digits.substring(1)` to strip the leading `0`
  /// from the local form `01XXXXXXXXX`, producing `tel:881877913760`
  /// (12 digits after `tel:`) instead of the correct
  /// `tel:8801877913760` (13 digits). That malformed value was
  /// forwarded to bdapps, the operator rejected it with E1951
  /// ("Format of the address is invalid"), and every subsequent
  /// `check_subscription` call returned HTTP 502 — locking the user
  /// out of the dashboard.
  ///
  /// The fixed implementation routes every input through
  /// [PhoneNumberUtils.normalizeTo880], so a `01XXXXXXXXX` always
  /// produces `tel:880XXXXXXXXXX` (13 digits), `1XXXXXXXXX` produces
  /// `tel:8801XXXXXXXXX`, and `tel:…` values are passed through.
  String _formatSubscriberId(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.toLowerCase().startsWith('tel:')) return trimmed;
    final e164 = phone.normalizeTo880(trimmed);
    if (e164 != null) return 'tel:$e164';
    // Last-resort: digits-only, length 1..14. Never throws.
    final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    return 'tel:$digits';
  }

  Map<String, dynamic>? _bodyAsMap(dynamic body) {
    if (body is Map<String, dynamic>) return body;
    if (body is Map) return Map<String, dynamic>.from(body);
    return null;
  }
}

enum SubscriptionAction { subscribe, unsubscribe }
