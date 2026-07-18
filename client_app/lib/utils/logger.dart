import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// Production-safe logger.
///
/// Wraps `dart:developer.log` so:
///   * In release builds it can be silenced / routed to a backend.
///   * Sensitive fields (passwords, tokens, OTPs) are **never** printed,
///     even in debug mode — callers must redact themselves before passing
///     strings to this class.
///
/// Replace this implementation with a Crashlytics/Sentry call in the
/// future without changing call sites.
class AppLogger {
  AppLogger._();

  static const String _channel = 'quiz_app';

  /// Verbose debugging info.
  static void debug(String message, {Object? error, StackTrace? stackTrace}) {
    if (kDebugMode) {
      developer.log(
        message,
        name: _channel,
        level: 500,
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Routine lifecycle events.
  static void info(String message, {Object? error, StackTrace? stackTrace}) {
    developer.log(
      message,
      name: _channel,
      level: 800,
      error: error,
      stackTrace: stackTrace,
    );
  }

  /// Recoverable problems that are expected (e.g. OTP max attempts).
  static void warn(String message, {Object? error, StackTrace? stackTrace}) {
    developer.log(
      message,
      name: _channel,
      level: 900,
      error: error,
      stackTrace: stackTrace,
    );
  }

  /// Unexpected exceptions.
  static void error(String message, {Object? error, StackTrace? stackTrace}) {
    developer.log(
      message,
      name: _channel,
      level: 1000,
      error: error,
      stackTrace: stackTrace,
    );
  }
}

/// Helper: scrub obvious secrets out of a string before logging it.
///
/// Replaces:
///   * "password=..." tokens (until next whitespace or comma)
///   * Anything that looks like a Bearer token (after the literal "Bearer ")
String redactSecrets(String input) {
  var out = input.replaceAllMapped(
    RegExp(r'password=([^,\s&]+)', caseSensitive: false),
    (m) => 'password=***',
  );
  out = out.replaceAllMapped(
    RegExp(r'(Bearer\s+)[A-Za-z0-9._\-]+', caseSensitive: false),
    (m) => '${m.group(1)}***',
  );
  return out;
}
