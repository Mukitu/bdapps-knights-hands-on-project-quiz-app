/// Bounds-safe Bangladeshi mobile number helpers.
///
/// The PHP backend accepts MSISDNs in multiple equivalent forms:
///
///   * `01XXXXXXXXX`       (11 digits, leading 0)
///   * `1XXXXXXXXX`        (10 digits, no leading 0)
///   * `+880XXXXXXXXX`     (E.164)
///   * `880XXXXXXXXX`      (international without `+`)
///   * `0XXXXXXXXXX`       (10-digit typo that some users type)
///
/// Robi (`018`) and Airtel (`016`) prefixes are the only officially
/// supported carriers, but the UI does not hard-reject other
/// operators — the server decides. We therefore accept any
/// `1[3-9][0-9]{8}` form for *display* and only sanitize it.
///
/// Every function in this file is pure, defensive, and bounds-safe:
/// it never assumes the input has any particular length and never
/// throws.
library;

/// Strip everything except `0-9` and an optional leading `+`.
String _onlyDigitsWithPlus(String input) {
  final buf = StringBuffer();
  var sawPlus = false;
  for (final ch in input.codeUnits) {
    if (ch == 0x2B /* '+' */ ) {
      sawPlus = true;
      continue;
    }
    if (ch >= 0x30 && ch <= 0x39 /* 0-9 */ ) {
      buf.writeCharCode(ch);
    }
  }
  if (sawPlus) {
    return '+${buf.toString()}';
  }
  return buf.toString();
}

/// Normalize a free-form phone string into the canonical
/// `880XXXXXXXXXX` (13 digits, no leading `+`) form expected by the
/// PHP backend, or `null` if the input is not a recognizable BD
/// mobile number.
///
/// Accepted shapes (case-sensitive digits only):
///   * `+880XXXXXXXXX`        → `880XXXXXXXXXX`
///   * `880XXXXXXXXXX`        → as-is (validated length)
///   * `01XXXXXXXXX`          → `8801XXXXXXXXX`
///   * `1XXXXXXXXX`           → `8801XXXXXXXXX`
///
/// Anything shorter than 9 digits or longer than 14 digits returns
/// `null`. Non-BD prefixes return `null` only when the input has
/// digits but does not match any of the four shapes above.
String? normalizeTo880(String raw) {
  if (raw.isEmpty) return null;
  var withPlus = _onlyDigitsWithPlus(raw);
  String digits;
  if (withPlus.startsWith('+')) {
    digits = withPlus.substring(1);
  } else {
    digits = withPlus;
  }
  if (digits.isEmpty) return null;
  // The accepted BD E.164 without '+' is exactly 13 digits starting
  // with `880` (880 1XXXXXXXXX). Anything 880-prefixed but a
  // different length is not ours.
  if (digits.startsWith('880')) {
    return digits.length == 13 ? digits : null;
  }
  if (digits.startsWith('01') && digits.length == 11) {
    return '880${digits.substring(1)}';
  }
  if (digits.length == 10 &&
      digits.startsWith('1') &&
      RegExp(r'^[1-9]$').hasMatch(digits.substring(1, 2))) {
    return '880$digits';
  }
  return null;
}

/// Normalize any acceptable phone form to `01XXXXXXXXX` (local form,
/// 11 digits) for storage in SharedPreferences and for matching
/// against Firestore doc ids. Returns `null` for malformed input.
String? normalizeToLocal01(String raw) {
  final e164ish = normalizeTo880(raw);
  if (e164ish == null) return null;
  if (e164ish.length == 13 && e164ish.startsWith('880')) {
    // Drop the `880` country prefix and re-attach the local `0`.
    return '0${e164ish.substring(3)}';
  }
  return null;
}

/// Convert a stored local phone (`01XXXXXXXXX` or empty) into the
/// 10-digit form the UI text field expects (no leading 0, no country
/// prefix). Returns empty string for any unrecognized shape so the
/// field stays blank instead of crashing.
String stripToUiDigits(String raw) {
  if (raw.isEmpty) return '';
  var withPlus = _onlyDigitsWithPlus(raw);
  String digits;
  if (withPlus.startsWith('+')) {
    digits = withPlus.substring(1);
  } else {
    digits = withPlus;
  }
  if (digits.isEmpty) return '';
  if (digits.startsWith('880') && digits.length == 13) {
    digits = digits.substring(2); // 880XXXXXXXXXX → 0XXXXXXXXXX
  }
  if (digits.startsWith('01') && digits.length == 11) {
    return digits.substring(1); // 01XXXXXXXXX → 1XXXXXXXXX
  }
  if (digits.length == 10 && digits.startsWith('1')) {
    return digits;
  }
  if (digits.length == 9 && digits.startsWith('1')) {
    return digits;
  }
  if (digits.length > 10) {
    // Best-effort: keep the trailing 10 digits.
    return digits.substring(digits.length - 10);
  }
  return digits;
}

/// Display formatter: returns a human-readable form such as
/// `+880 18XXXXXXXX` for any of the supported inputs, or a safe
/// fallback if the value is unrecognized.
String formatForDisplay(String raw) {
  if (raw.isEmpty) return 'Not set';
  final e164ish = normalizeTo880(raw);
  if (e164ish == null) {
    // Fall back to digit-only safe display, never throw.
    final digits = _onlyDigitsWithPlus(raw);
    return digits.isEmpty ? 'Not set' : digits;
  }
  // e164ish = 8801XXXXXXXXX
  return '+880 ${e164ish.substring(3)}';
}

/// True when [value] matches a 10-digit BD mobile number starting
/// with `1[3-9]`. The PHP backend uses the same regex.
bool isValidBdLocal10(String value) {
  if (value.isEmpty) return false;
  return RegExp(r'^1[3-9][0-9]{8}$').hasMatch(value);
}
