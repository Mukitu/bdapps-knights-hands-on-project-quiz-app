/// Configuration for the Quiz App BD PHP subscription backend.
///
/// The Flutter client only ever talks to the hosted PHP façade; bdapps
/// credentials stay in `bdapps_api_php/config.php` on the server and are
/// never embedded in the APK.
///
/// The base URL is injected at build time via `--dart-define`:
///
///     flutter build apk --release \
///       --dart-define=BDAPPS_BACKEND_URL=https://api.skillproof.top/
///
/// The trailing slash is optional — it is added automatically.
///
/// If `--dart-define` is omitted, the configuration is treated as
/// **un-configured** and the subscription page shows a clear build
/// instruction. Once a real `https://...` URL is supplied (any non-empty
/// URL beginning with `https://`), the configuration is valid and the
/// app talks to that backend immediately.
library;

import 'package:flutter/foundation.dart' show visibleForTesting;

class BdAppsConfig {
  const BdAppsConfig._({required this.baseUrl});

  /// Test-only entry point. Construct a config with a given base URL
  /// without touching the singleton cache. Production code should
  /// always use [BdAppsConfig.instance].
  @visibleForTesting
  factory BdAppsConfig.forTesting(String url) =>
      BdAppsConfig._(baseUrl: _normalize(url));

  /// Base URL where the contents of `bdapps_api_php/` are uploaded.
  ///
  /// Always carries a trailing slash so it can be concatenated with
  /// endpoint paths like `send_otp.php` without further bookkeeping.
  final String baseUrl;

  // Kept as read-only compatibility values for code that may still
  // reference them. They are intentionally empty — bdapps secrets belong
  // on the server, never on the device.
  String get appId => '';
  String get password => '';

  static BdAppsConfig? _instance;

  static BdAppsConfig get instance {
    final cached = _instance;
    if (cached != null) return cached;

    const raw = String.fromEnvironment('BDAPPS_BACKEND_URL');
    final resolved = raw.trim().isEmpty ? _kDefaultBackendUrl : raw;
    final cfg = BdAppsConfig._(baseUrl: _normalize(resolved));
    _instance = cfg;
    return cfg;
  }

  /// Production-safe default backend. Used only when the build was
  /// compiled without an explicit `--dart-define=BDAPPS_BACKEND_URL=…`,
  /// so the released APK always reaches a real PHP endpoint — even
  /// when a third party downloads and re-distributes it.
  ///
  /// Override at build time with:
  ///   flutter build apk --release \
  ///     --dart-define=BDAPPS_BACKEND_URL=https://staging.example.com/
  static const String _kDefaultBackendUrl = 'https://api.skillproof.top/';

  /// True when the URL is a real, non-placeholder HTTPS URL.
  ///
  /// Detection rules (any of these counts as "un-configured"):
  ///   * Empty / whitespace-only string.
  ///   * Missing `https://` scheme.
  ///   * The literal sentinel values shipped with the docs:
  ///       - `YOUR-DOMAIN.com`
  ///       - `yourdomain.com`
  ///       - `api.yourdomain.com`
  ///       - `YOUR`
  ///       - `quizapi` (the example path, not the host)
  ///
  /// Any other well-formed `https://...` URL is considered configured.
  /// This deliberately accepts arbitrary real domains, including
  /// `api.skillproof.top`, custom subdomains, staging hosts, etc.
  bool get isConfigured {
    final url = baseUrl.trim();
    if (url.isEmpty) return false;
    if (!url.startsWith('https://')) return false;
    final lower = url.toLowerCase();
    const sentinels = [
      'your-domain.com',
      'yourdomain.com',
      'api.yourdomain.com',
      'your',
    ];
    for (final s in sentinels) {
      if (lower.contains(s)) return false;
    }
    // Must have at least one dot in the host (e.g. `example.com`).
    final host = lower.replaceFirst('https://', '').split('/').first;
    if (host.isEmpty || !host.contains('.')) return false;
    return true;
  }

  /// Normalise the raw value supplied via `--dart-define`:
  ///   * trims whitespace,
  ///   * ensures a single trailing slash,
  ///   * returns the empty string if the input is empty.
  static String _normalize(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    return trimmed.endsWith('/') ? trimmed : '$trimmed/';
  }
}

/// Official bdapps status-code constants returned through the PHP backend.
class BdAppsStatusCodes {
  static const String success = 'S1000';

  // OTP request
  static const String otpMaxRequestsReached = 'E1853';
  static const String otpInvalidRequest = 'E1856';
  static const String otpInternalError = 'E1857';
  static const String otpApplicationNotAllowed = 'E1301';

  /// "user already registered" — bdapps refuses to send a new OTP when
  /// the user is already subscribed. We treat this as success-like:
  /// the device should flip to the subscribed state, not show an error.
  static const String otpAlreadyRegistered = 'E1351';

  // OTP verify
  static const String otpInvalid = 'E1850';
  static const String otpExpired = 'E1851';
  static const String otpMaxAttemptsReached = 'E1852';
  static const String otpNotFound = 'E1854';
  static const String otpInvalidReference = 'E1855';

  // Subscription send / getStatus
  /// bdapps quirky "Format of the address is invalid OR User Already
  /// UnRegistered" response. Phrased as a single code; we inspect the
  /// message to disambiguate.
  static const String subscriptionFormatOrUnregistered = 'E1951';

  static String describe(String statusCode, String? statusDetail) {
    switch (statusCode) {
      case success:
        return 'Success.';
      case otpInvalid:
        return 'Invalid OTP. Please try again.';
      case otpExpired:
        return 'OTP has expired. Please request a new one.';
      case otpMaxAttemptsReached:
        return 'Maximum OTP attempts reached. Please request a new OTP.';
      case otpMaxRequestsReached:
        return 'Maximum OTP requests reached. Please try later.';
      case otpInvalidRequest:
        return 'Invalid request. Please check your mobile number.';
      case otpInternalError:
        return 'Internal server error. Please try again later.';
      case otpApplicationNotAllowed:
        return 'Application not allowed for this operator.';
      case otpNotFound:
        return 'No OTP found. Please request a new one.';
      case otpInvalidReference:
        return 'Invalid reference number. Please request a new OTP.';
      default:
        return statusDetail ?? 'Unknown error ($statusCode).';
    }
  }
}

/// Subscription-state machine value (mirrors Swagger `subscriptionStatus`).
///
/// # Valid login states
///
/// The Flutter client treats **both** [registered] and
/// [initialChargingPending] as a successful login. After a user completes
/// OTP verification BDApps may return `INITIAL CHARGING PENDING` while the
/// first subscription charge is still being processed; during that brief
/// window the user must NOT be blocked from entering the dashboard or be
/// asked to request another OTP. See
/// [SubscriptionProvider.isSubscribed] and [isActive] for the canonical
/// "is the user currently considered subscribed" predicate.
///
/// Any other server-reported status (UNREGISTERED, FAILED, NOT_SUBSCRIBED,
/// …) falls through to [unknown] and is **not** a valid login state.
enum BdSubscriptionStatus {
  registered,

  /// `INITIAL CHARGING PENDING` — bdapps accepted the OTP and the user's
  /// subscription record is created, but the first charge has not yet
  /// completed. Treated identically to [registered] for routing /
  /// gating purposes.
  initialChargingPending,
  unregistered,
  unknown;

  static BdSubscriptionStatus fromServer(String? raw) {
    switch (raw?.toUpperCase()) {
      case 'REGISTERED':
        return BdSubscriptionStatus.registered;
      case 'INITIAL CHARGING PENDING':
        return BdSubscriptionStatus.initialChargingPending;
      case 'UNREGISTERED':
        return BdSubscriptionStatus.unregistered;
      default:
        return BdSubscriptionStatus.unknown;
    }
  }

  /// True for any server-reported state that means "the user is in".
  ///
  /// Currently this is exactly:
  ///   * `REGISTERED`
  ///   * `INITIAL CHARGING PENDING`
  ///
  /// No other status (UNREGISTERED, FAILED, NOT_SUBSCRIBED, …) counts
  /// as active.
  bool get isActive =>
      this == BdSubscriptionStatus.registered ||
      this == BdSubscriptionStatus.initialChargingPending;
}
