import 'dart:math';

/// Generates short, URL-safe idempotency keys for Firestore document IDs.
///
/// We can't pull `uuid` in without adding a dependency, so we use a
/// RFC-4122-like v4 generator built from `Random.secure()` (cryptographic
/// quality) plus an `IdempotencyKey:` namespace prefix to make intent clear.
class IdempotencyKey {
  /// e.g. `IdempotencyKey:9f3b0c2e-1a4f-4d6e-9b8c-2e0a8f0e5b3d`
  static String generate({String prefix = 'IdempotencyKey'}) {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    // RFC4122 variant/version bits for v4
    bytes[6] = (bytes[6] & 0x0F) | 0x40;
    bytes[8] = (bytes[8] & 0x3F) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    // Bounds-safe slicing — `hex` is always 32 chars here (16 bytes × 2),
    // but defensive guards ensure we never throw even on an unexpected
    // platform / format change.
    String slice(int start, [int? end]) {
      final s = start.clamp(0, hex.length);
      final e = (end ?? hex.length).clamp(s, hex.length);
      return hex.substring(s, e);
    }

    final id =
        '${slice(0, 8)}-${slice(8, 12)}-'
        '${slice(12, 16)}-${slice(16, 20)}-${slice(20)}';
    return '$prefix:$id';
  }

  /// Strip the namespace prefix off (some call sites want the bare UUID).
  static String raw() {
    final s = generate();
    final colonIdx = s.indexOf(':');
    return colonIdx >= 0 && colonIdx < s.length - 1
        ? s.substring(colonIdx + 1)
        : s;
  }
}
