import 'dart:async';
import 'dart:math';

import '../config/bdapps_config.dart';
import '../models/subscription_status.dart';
import 'logger.dart';

/// Configuration for [retryWithBackoff].
class RetryConfig {
  const RetryConfig({
    this.maxAttempts = 3,
    this.initialDelay = const Duration(milliseconds: 500),
    this.maxDelay = const Duration(seconds: 5),
    this.jitter = 0.25,
  });

  /// Total number of tries (1 == no retry).
  final int maxAttempts;

  /// First back-off window.
  final Duration initialDelay;

  /// Cap on the back-off window.
  final Duration maxDelay;

  /// Random jitter as a fraction of the computed delay (0.0 – 1.0).
  final double jitter;
}

/// Runs [op] with exponential backoff. Retries only on transient errors
/// (network failures and HTTP 5xx) per the Swagger best practices.
/// Validation errors (4xx) and explicit `BdAppsErrorKind.validation`
/// failures fail fast.
Future<T> retryWithBackoff<T>(
  Future<T> Function() op, {
  RetryConfig config = const RetryConfig(),
  String label = 'api-call',
}) async {
  int attempt = 0;
  while (true) {
    attempt++;
    try {
      return await op();
    } catch (e, st) {
      final isLast = attempt >= config.maxAttempts;
      final transient = _isTransient(e);
      AppLogger.warn('[$label] attempt $attempt failed: ${e.runtimeType}: $e');
      if (!transient || isLast) {
        AppLogger.warn(
          '[$label] giving up (transient=$transient, last=$isLast)',
        );
        // ignore: avoid_returning_null
        Error.throwWithStackTrace(e, st);
      }
      final delay = _computeDelay(attempt, config);
      AppLogger.info('[$label] retrying in ${delay.inMilliseconds}ms');
      await Future<void>.delayed(delay);
    }
  }
}

bool _isTransient(Object error) {
  // Treat network failures / timeouts as transient.
  if (error is TimeoutException) return true;
  if (error.toString().contains('SocketException')) return true;
  if (error.toString().contains('Connection refused')) return true;
  if (error.toString().contains('Connection reset')) return true;
  if (error.toString().contains('HandshakeException')) return true;
  // Server errors (5xx) from the bdapps HTTP layer.
  if (error is BdAppsException && error.kind == BdAppsErrorKind.http) {
    final code = int.tryParse(error.statusCode.replaceFirst('HTTP_', ''));
    if (code != null && code >= 500) return true;
  }
  // Validation errors and explicit user errors are NOT transient.
  if (error is BdAppsException &&
      (error.kind == BdAppsErrorKind.validation ||
          error.kind == BdAppsErrorKind.server)) {
    // Only retry server errors that look transient; the rest fail fast.
    return error.kind == BdAppsErrorKind.server &&
        _looksTransient(error.statusCode);
  }
  return false;
}

bool _looksTransient(String statusCode) {
  // Anything starting with E18* or E13* is a deterministic client error
  // (invalid OTP, max attempts, etc.) and must NOT be retried.
  if (statusCode.startsWith('E1')) return false;
  if (statusCode == BdAppsStatusCodes.success) return false;
  return true;
}

Duration _computeDelay(int attempt, RetryConfig cfg) {
  final base = cfg.initialDelay.inMilliseconds * pow(2, attempt - 1).toInt();
  final capped = base > cfg.maxDelay.inMilliseconds
      ? cfg.maxDelay.inMilliseconds
      : base;
  final jitterRange = (capped * cfg.jitter).round();
  final rnd = Random().nextInt(jitterRange * 2 + 1) - jitterRange;
  return Duration(milliseconds: capped + rnd);
}
