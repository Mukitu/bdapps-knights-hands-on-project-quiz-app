import 'package:flutter/material.dart';

/// Central typography tokens for Quiz App BD.
///
/// **All fonts are platform defaults** — we intentionally do NOT use
/// `google_fonts` here. The previous implementation called
/// `GoogleFonts.manrope(...)` / `GoogleFonts.inter(...)` which the
/// `google_fonts` package serves by downloading a font file from
/// `fonts.gstatic.com` the first time the family is referenced.
/// That download is async; depending on the device's network state
/// and the response latency of `fonts.gstatic.com`, the very first
/// paint of the splash could be delayed by **multiple seconds**
/// (or forever if the CDN is unreachable on a constrained mobile
/// network). That was the production regression that produced a
/// permanent white screen on cold launch — the widget tree was
/// blocked waiting on a font that never arrived.
///
/// Manrope / Inter were originally chosen for their legibility on
/// small screens, but the OS-native fonts render just as well and
/// have **zero network dependency**. We trade a small visual delta
/// for an offline-safe launch.
class AppTypography {
  AppTypography._();

  /// The font family used everywhere in the app. Falls back to
  /// whatever the host platform picks when this family isn't
  /// installed (always true on Android out-of-the-box).
  static const String _family = 'sans-serif';

  static TextTheme buildTextTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final primary = isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondary = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF475569);

    TextStyle display(
      Color color,
      double size,
      FontWeight weight, {
      double letterSpacing = 0,
      double height = 1.2,
    }) => TextStyle(
      fontFamily: _family,
      fontSize: size,
      fontWeight: weight,
      letterSpacing: letterSpacing,
      color: color,
      height: height,
    );

    return TextTheme(
      displayLarge: display(
        primary,
        52,
        FontWeight.w800,
        letterSpacing: -2,
        height: 1.05,
      ),
      displayMedium: display(
        primary,
        40,
        FontWeight.w800,
        letterSpacing: -1.4,
        height: 1.08,
      ),
      displaySmall: display(
        primary,
        32,
        FontWeight.w800,
        letterSpacing: -1,
        height: 1.12,
      ),
      headlineLarge: display(
        primary,
        28,
        FontWeight.w800,
        letterSpacing: -0.7,
        height: 1.18,
      ),
      headlineMedium: display(
        primary,
        24,
        FontWeight.w700,
        letterSpacing: -0.5,
        height: 1.2,
      ),
      headlineSmall: display(
        primary,
        20,
        FontWeight.w700,
        letterSpacing: -0.3,
        height: 1.25,
      ),
      titleLarge: display(primary, 18, FontWeight.w700, letterSpacing: -0.2),
      titleMedium: display(primary, 16, FontWeight.w700),
      titleSmall: display(primary, 14, FontWeight.w700),
      bodyLarge: display(secondary, 16, FontWeight.w400, height: 1.55),
      bodyMedium: display(secondary, 14, FontWeight.w400, height: 1.5),
      bodySmall: display(secondary, 12, FontWeight.w500, height: 1.4),
      labelLarge: display(primary, 14, FontWeight.w700, letterSpacing: 0.1),
      labelMedium: display(secondary, 12, FontWeight.w700, letterSpacing: 0.2),
      labelSmall: display(secondary, 11, FontWeight.w700, letterSpacing: 0.4),
    );
  }
}
