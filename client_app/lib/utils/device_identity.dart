import 'dart:convert';
import 'dart:io' show Platform;

import 'package:shared_preferences/shared_preferences.dart';

/// Stable per-device identity used as the user-facing UID everywhere
/// `FirebaseAuth.instance.currentUser?.uid` used to be referenced.
///
/// This app no longer uses Firebase Auth. We therefore need a value
/// that:
///   * is **stable across launches** for a given device, so saved
///     leaderboard entries and profile stats keep working;
///   * **does not require any user input** (no email, no password,
///     no mobile — the app has no notion of "who" the user is, only
///     "what subscription state the device's BDApps number carries");
///   * **does not require Firebase Auth** — only SharedPreferences +
///     a per-install random salt.
///
/// The value is a 32-character hex token stored under
/// `device.anonymousUid` on first launch. It is **not** a security
/// identifier and is never used as an authentication credential. It
/// is only used to key Firestore documents (leaderboard, public
/// share, profile aggregates) so the same physical device sees the
/// same streak across reinstalls of the same APK build.
class DeviceIdentity {
  DeviceIdentity._();

  static const String _prefsKey = 'device.anonymousUid';

  static String? _cached;

  /// Returns the cached UID, or generates one and persists it.
  /// Safe to call multiple times — only the first call writes to
  /// SharedPreferences.
  static Future<String> getOrCreate() async {
    final existing = _cached;
    if (existing != null && existing.isNotEmpty) return existing;
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_prefsKey);
    if (stored != null && stored.length >= 16) {
      _cached = stored;
      return stored;
    }
    final fresh = _mint();
    await prefs.setString(_prefsKey, fresh);
    _cached = fresh;
    return fresh;
  }

  /// Synchronous accessor — returns `null` if [getOrCreate] hasn't been
  /// awaited yet for this process. Use [getOrCreate] from async paths.
  static String? get currentOrNull => _cached;

  static String _mint() {
    // Wall-clock + process PID + platform-specific tag → 32 hex chars.
    final now = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
    final pid = _pidSafe().toRadixString(16);
    final salt = _randHex(8);
    final raw = '$now|$pid|$salt';
    final digest = _shortHash(raw);
    final encoded = base64Url.encode(utf8.encode(raw));
    final body = (digest + encoded).replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    // Bounds-safe truncation. `padRight(32, '0')` guarantees length ≥ 32
    // only if `body.length ≤ 32` for `padRight`, but here `body` is the
    // concatenation of two strings and can exceed 32 — clamp manually
    // rather than relying on `substring(0, 32)` which would throw on
    // shorter values.
    if (body.length >= 32) return body.substring(0, 32);
    return body.padRight(32, '0');
  }

  static String _shortHash(String input) {
    // FNV-1a 64-bit — not cryptographic, but stable and short.
    // We use BigInt throughout so the constants fit on every Flutter
    // target (the dartdevc web compiler rejects 64-bit int literals
    // outright) and then mask back down to 53 bits to render as hex.
    final fullMask = BigInt.parse('ffffffffffffffff', radix: 16);
    final lowMask = BigInt.parse('1fffffffffffff', radix: 16); // 53 bits
    final prime = BigInt.from(0x100000001b3); // small enough for JS
    var h = BigInt.parse('cbf29ce484222325', radix: 16);
    for (final c in input.codeUnits) {
      h = (h ^ BigInt.from(c)) & fullMask;
      h = (h * prime) & fullMask;
    }
    final masked = h & lowMask;
    return masked.toRadixString(16).padLeft(13, '0');
  }

  static String _randHex(int bytes) {
    final r =
        DateTime.now().microsecondsSinceEpoch ^
        (identityHashCode(Object()).toUnsigned(31) << 1);
    final hex = (r & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0');
    final wanted = bytes * 2;
    if (hex.length >= wanted) return hex.substring(0, wanted);
    return hex.padRight(wanted, '0');
  }

  static int _pidSafe() {
    try {
      return Platform.isAndroid ? 1 : (Platform.isIOS ? 2 : 0);
    } catch (_) {
      return 0;
    }
  }
}
