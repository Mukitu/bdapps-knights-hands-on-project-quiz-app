import 'package:flutter/material.dart';

/// Canonical category definition used by the quiz app.
///
/// Why this shape
/// --------------
/// - `slug`: stable, URL-safe identifier used by analytics, deep links and
///   backend lookups. Never localize this — it is the key, not the display
///   value.
/// - `name`: human-readable label shown in the UI.
/// - `questionCount`: how many questions the backend/AI should produce for
///   this category right now. Used by the dashboard metric and to show
///   "N questions" on the card.
/// - `icon`: Material icon used in the card chrome (always visible even if
///   the network image fails).
/// - `color`: brand color for the card gradient + icon badge. Matches the
///   category palette on the dashboard.
/// - `imageUrl`: production-ready, hosted thumbnail (HTTPS, deterministic,
///   cacheable). Falls back gracefully to a gradient if the network fails.
/// - `popular` / `isNew`: feature flags used by the Popular / New tabs on
///   the discovery screen.
/// - `opentdbCategoryId`: optional OpenTriviaDB category id so we can fall
///   back to a static source if AI generation fails.
///
/// Image dimensions: 800x600 (4:3) so the same asset renders crisply on
/// phone, tablet and the share-card hero without scaling artefacts.
class QuizCategory {
  /// Stable slug used in URLs, analytics and backend lookups.
  final String slug;

  /// Display name shown to users. May be localized in the future.
  final String name;

  /// Live question count surfaced on the card.
  final int questionCount;

  /// Material icon used inside the card overlay.
  final IconData icon;

  /// Accent color used for the card gradient + icon badge.
  final Color color;

  /// HTTPS thumbnail URL. Should be cached by `CachedNetworkImage`.
  final String imageUrl;

  /// Whether this category is featured in the "Popular" tab.
  final bool popular;

  /// Whether this category is featured in the "New" tab.
  final bool isNew;

  /// Optional OpenTriviaDB id used as a fallback question source.
  final int? opentdbCategoryId;

  const QuizCategory({
    required this.slug,
    required this.name,
    required this.questionCount,
    required this.icon,
    required this.color,
    required this.imageUrl,
    this.popular = false,
    this.isNew = false,
    this.opentdbCategoryId,
  });

  /// JSON constructor — lets us ship a backend endpoint or local asset
  /// (e.g. `assets/data/categories.json`) and parse the same model.
  factory QuizCategory.fromJson(Map<String, dynamic> json) {
    return QuizCategory(
      slug: json['slug'] as String,
      name: json['name'] as String,
      questionCount: (json['questionCount'] as num?)?.toInt() ?? 0,
      icon: _iconFromCodePoint(
        (json['iconCodePoint'] as num?)?.toInt() ?? 0xf3c9, // Icons.quiz
      ),
      color: _colorFromHex(json['colorHex'] as String? ?? '#2563EB'),
      imageUrl: json['imageUrl'] as String,
      popular: json['popular'] as bool? ?? false,
      isNew: json['isNew'] as bool? ?? false,
      opentdbCategoryId: (json['opentdbCategoryId'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
    'slug': slug,
    'name': name,
    'questionCount': questionCount,
    'iconCodePoint': icon.codePoint,
    'colorHex':
        '#${color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}',
    'imageUrl': imageUrl,
    'popular': popular,
    'isNew': isNew,
    'opentdbCategoryId': opentdbCategoryId,
  };

  @override
  bool operator ==(Object other) =>
      other is QuizCategory &&
      other.slug == slug &&
      other.name == name &&
      other.questionCount == questionCount &&
      other.imageUrl == imageUrl &&
      other.popular == popular &&
      other.isNew == isNew;

  @override
  int get hashCode =>
      Object.hash(slug, name, questionCount, imageUrl, popular, isNew);
}

// ── helpers ───────────────────────────────────────────────────────────────

IconData _iconFromCodePoint(int codePoint) {
  // `IconData` is a `const`-friendly wrapper around a font codepoint. We
  // deliberately construct a *non-const* instance here because `codePoint`
  // arrives from JSON (runtime data, not a literal). The lint
  // `non_const_argument_for_const_parameter` is therefore impossible to
  // satisfy at this call site; ignore it for the single construction line.
  // ignore: non_const_argument_for_const_parameter
  return IconData(codePoint, fontFamily: 'MaterialIcons');
}

Color _colorFromHex(String hex) {
  final cleaned = hex.replaceFirst('#', '').toUpperCase();
  final value = int.tryParse(cleaned, radix: 16) ?? 0xFF2563EB;
  return Color(value);
}
