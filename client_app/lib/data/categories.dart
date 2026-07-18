import 'package:flutter/material.dart';

import '../models/quiz_category.dart';

/// Canonical category catalog.
///
/// Why a static list
/// -----------------
/// The backend currently doesn't expose a category endpoint, so this file is
/// the single source of truth for category names, icons, colors, slugs and
/// image assets. Both `CategoryPage` (Discover) and `QuizProvider`
/// (`categoryName` round-tripping) read from this list, so any rename must
/// happen here and only here.
///
/// When the backend eventually exposes `/api/v1/categories`, swap
/// [allCategories] for a fetched list. The shape stays identical so no other
/// call site needs to change.
class Categories {
  Categories._();

  /// Hero / card image dimensions (4:3) — used by both [QuizCategoryWidget]
  /// and the share-card renderer so cached assets line up.
  static const Size cardImageSize = Size(800, 600);

  // ── public catalog ──────────────────────────────────────────────────────

  static final List<QuizCategory> allCategories = [
    QuizCategory(
      slug: 'mathematics',
      name: 'Mathematics',
      questionCount: 12,
      icon: Icons.calculate_rounded,
      color: const Color(0xFF2563EB),
      imageUrl: 'assets/categories/mathematics.jpg',
      popular: true,
      opentdbCategoryId: 19, // https://opentdb.com/api.php?category=19
    ),
    QuizCategory(
      slug: 'science',
      name: 'Science & Nature',
      questionCount: 15,
      icon: Icons.science_rounded,
      color: const Color(0xFF10B981),
      imageUrl: 'assets/categories/science.jpg',
      popular: true,
      opentdbCategoryId: 17,
    ),
    QuizCategory(
      slug: 'history',
      name: 'History',
      questionCount: 14,
      icon: Icons.history_edu_rounded,
      color: const Color(0xFFF59E0B),
      imageUrl: 'assets/categories/history.jpg',
      popular: true,
      opentdbCategoryId: 23,
    ),
    QuizCategory(
      slug: 'geography',
      name: 'Geography',
      questionCount: 11,
      icon: Icons.public_rounded,
      color: const Color(0xFF8B5CF6),
      imageUrl: 'assets/categories/geography.jpg',
      opentdbCategoryId: 22,
    ),
    QuizCategory(
      slug: 'sports',
      name: 'Sports',
      questionCount: 16,
      icon: Icons.sports_soccer_rounded,
      color: const Color(0xFFEF4444),
      imageUrl: 'assets/categories/sports.jpg',
      popular: true,
      opentdbCategoryId: 21,
    ),
    QuizCategory(
      slug: 'entertainment',
      name: 'Entertainment',
      questionCount: 18,
      icon: Icons.movie_filter_rounded,
      color: const Color(0xFFEC4899),
      imageUrl: 'assets/categories/entertainment.jpg',
      popular: true,
      opentdbCategoryId: 11,
    ),
    QuizCategory(
      slug: 'art',
      name: 'Art & Literature',
      questionCount: 13,
      icon: Icons.palette_rounded,
      color: const Color(0xFF6366F1),
      imageUrl: 'assets/categories/art.jpg',
      isNew: true,
      opentdbCategoryId: 25,
    ),
    QuizCategory(
      slug: 'technology',
      name: 'Technology',
      questionCount: 17,
      icon: Icons.memory_rounded,
      color: const Color(0xFF14B8A6),
      imageUrl: 'assets/categories/technology.jpg',
      isNew: true,
      opentdbCategoryId: 18,
    ),
    QuizCategory(
      slug: 'music',
      name: 'Music',
      questionCount: 14,
      icon: Icons.music_note_rounded,
      color: const Color(0xFFEAB308),
      imageUrl: 'assets/categories/music.jpg',
      isNew: true,
      opentdbCategoryId: 12,
    ),
    QuizCategory(
      slug: 'general',
      name: 'General Knowledge',
      questionCount: 20,
      icon: Icons.lightbulb_rounded,
      color: const Color(0xFF78716C),
      imageUrl: 'assets/categories/general.jpg',
      isNew: true,
      opentdbCategoryId: 9,
    ),
  ];

  // ── accessors ───────────────────────────────────────────────────────────

  /// Returns the subset of categories marked `popular: true`.
  static List<QuizCategory> get popular =>
      allCategories.where((c) => c.popular).toList(growable: false);

  /// Returns the subset of categories marked `isNew: true`.
  static List<QuizCategory> get fresh =>
      allCategories.where((c) => c.isNew).toList(growable: false);

  /// Lookup by slug — returns `null` if the slug is unknown. Used by deep
  /// links and analytics dashboards.
  static QuizCategory? bySlug(String slug) {
    for (final c in allCategories) {
      if (c.slug == slug) return c;
    }
    return null;
  }

  /// Lookup by display name — used as a fallback when a deep link / push
  /// notification only ships the human label.
  static QuizCategory? byName(String name) {
    for (final c in allCategories) {
      if (c.name == name) return c;
    }
    return null;
  }

  /// Total number of questions across every category — used by the
  /// dashboard metric card.
  static int get totalQuestions =>
      allCategories.fold(0, (sum, c) => sum + c.questionCount);
}
