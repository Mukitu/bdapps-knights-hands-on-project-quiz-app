import '../config/bdapps_config.dart';

/// Response from `POST /subscription/send`
/// (schema `x-responseOfUserSubscription` in the official Swagger doc).
///
/// Required response fields per Swagger:
///   * version
///   * statusCode
///   * statusDetail
///   * subscriptionStatus
class SubscriptionResponse {
  final String version;
  final String statusCode;
  final String statusDetail;
  final String? subscriptionStatus;

  const SubscriptionResponse({
    required this.version,
    required this.statusCode,
    required this.statusDetail,
    this.subscriptionStatus,
  });

  factory SubscriptionResponse.fromJson(Map<String, dynamic> json) {
    return SubscriptionResponse(
      version: (json['version'] ?? '').toString(),
      statusCode: (json['statusCode'] ?? '').toString(),
      statusDetail: (json['statusDetail'] ?? '').toString(),
      subscriptionStatus: json['subscriptionStatus']?.toString(),
    );
  }

  bool get isSuccess => statusCode == BdAppsStatusCodes.success;

  BdSubscriptionStatus get state =>
      BdSubscriptionStatus.fromServer(subscriptionStatus);
}

/// Response from `POST /otp/request`
/// (schema `x-responseOfOtpRequest`).
///
/// Required response fields per Swagger:
///   * version
///   * statusCode
///   * referenceNo
///   * statusDetail
///
/// Optional hint from the PHP facade:
///   * cooldown     — true when the server throttled the request itself
///                    (a prior OTP was sent less than 60 s ago). The
///                    Flutter client should treat this as "just wait,
///                    an OTP is already on its way", not as an error.
///   * retryAfter   — seconds until the cooldown clears.
class OtpRequestResponse {
  final String version;
  final String statusCode;
  final String statusDetail;
  final String? referenceNo;

  /// PHP-side throttle flag. True when the server refused to forward a
  /// duplicate OTP request within the cooldown window. The client
  /// should show the user a "please wait, OTP already sent" hint rather
  /// than the heavy "rate-limited" error.
  final bool cooldown;

  /// Seconds until the PHP-side cooldown clears. Null when [cooldown] is
  /// false. Used by the UI to render a "Resend available in N s" label.
  final int? retryAfter;

  const OtpRequestResponse({
    required this.version,
    required this.statusCode,
    required this.statusDetail,
    this.referenceNo,
    this.cooldown = false,
    this.retryAfter,
  });

  factory OtpRequestResponse.fromJson(Map<String, dynamic> json) {
    final retryAfterRaw = json['retryAfter'];
    return OtpRequestResponse(
      version: (json['version'] ?? '').toString(),
      statusCode: (json['statusCode'] ?? '').toString(),
      statusDetail: (json['statusDetail'] ?? '').toString(),
      referenceNo: json['referenceNo']?.toString(),
      cooldown: json['cooldown'] == true,
      retryAfter: retryAfterRaw is int
          ? retryAfterRaw
          : retryAfterRaw is num
          ? retryAfterRaw.toInt()
          : (retryAfterRaw is String ? int.tryParse(retryAfterRaw) : null),
    );
  }

  bool get isSuccess => statusCode == BdAppsStatusCodes.success;
}

/// Response from `POST /otp/verify`
/// (schema `x-responseOfOtpVerify`).
///
/// Required response fields per Swagger:
///   * version
///   * statusCode
///   * subscriptionStatus
///   * statusDetail
/// Optional:
///   * subscriberId (the masked MSISDN we should use in subsequent calls).
class OtpVerifyResponse {
  final String version;
  final String statusCode;
  final String statusDetail;
  final String? subscriptionStatus;
  final String? subscriberId;

  const OtpVerifyResponse({
    required this.version,
    required this.statusCode,
    required this.statusDetail,
    this.subscriptionStatus,
    this.subscriberId,
  });

  factory OtpVerifyResponse.fromJson(Map<String, dynamic> json) {
    return OtpVerifyResponse(
      version: (json['version'] ?? '').toString(),
      statusCode: (json['statusCode'] ?? '').toString(),
      statusDetail: (json['statusDetail'] ?? '').toString(),
      subscriptionStatus: json['subscriptionStatus']?.toString(),
      subscriberId: json['subscriberId']?.toString(),
    );
  }

  bool get isSuccess => statusCode == BdAppsStatusCodes.success;

  BdSubscriptionStatus get state =>
      BdSubscriptionStatus.fromServer(subscriptionStatus);
}

/// Response from `POST /subscription/getStatus`
/// (schema `x-responseOfSubscriberStatus`).
class SubscriberStatusResponse {
  final String version;
  final String statusCode;
  final String statusDetail;
  final String? subscriptionStatus;

  const SubscriberStatusResponse({
    required this.version,
    required this.statusCode,
    required this.statusDetail,
    this.subscriptionStatus,
  });

  factory SubscriberStatusResponse.fromJson(Map<String, dynamic> json) {
    return SubscriberStatusResponse(
      version: (json['version'] ?? '').toString(),
      statusCode: (json['statusCode'] ?? '').toString(),
      statusDetail: (json['statusDetail'] ?? '').toString(),
      subscriptionStatus: json['subscriptionStatus']?.toString(),
    );
  }

  bool get isSuccess => statusCode == BdAppsStatusCodes.success;

  BdSubscriptionStatus get state =>
      BdSubscriptionStatus.fromServer(subscriptionStatus);
}

/// Strongly-typed exception thrown by the bdapps service. We keep the
/// raw status fields available so the UI can render specific messages
/// from `BdAppsStatusCodes.describe(...)`.
class BdAppsException implements Exception {
  BdAppsException({
    required this.statusCode,
    required this.statusDetail,
    this.kind,
  });

  /// Status code from the server (e.g. `S1000`, `E1850`). For HTTP-level
  /// errors this will be something like `HTTP_500`.
  final String statusCode;

  /// Detailed message from the server, or a friendly fallback.
  final String statusDetail;

  /// Optional coarse classification used by callers to drive retry logic.
  final BdAppsErrorKind? kind;

  String get userMessage => kind == BdAppsErrorKind.http
      ? statusDetail
      : BdAppsStatusCodes.describe(statusCode, statusDetail);

  @override
  String toString() => 'BdAppsException($statusCode): $statusDetail';
}

/// Coarse error classification. The provider uses this to decide whether
/// to retry (network issues) or fail fast (bad input).
enum BdAppsErrorKind { http, server, validation, unknown }
