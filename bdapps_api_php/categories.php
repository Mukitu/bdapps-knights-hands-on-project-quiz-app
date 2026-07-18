<?php
/**
 * GET /categories.php
 *
 * Canonical category catalog for the Quiz App BD Flutter client.
 *
 * Why this endpoint exists
 * ------------------------
 * Category names, slugs, colors, icons and thumbnail URLs are the *single
 * source of truth* for the Discover screen. Today the Flutter client ships a
 * static list in `lib/data/categories.dart`; this endpoint mirrors it so:
 *
 *   1. The web build (which cannot use `Image.asset`) can hydrate the same
 *      categories with the relative URLs returned here.
 *   2. A future server-side Admin panel can use the same JSON to render a
 *      category manager without re-typing the catalog.
 *   3. Marketing dashboards can introspect which categories are flagged
 *      `popular` / `isNew` without grepping the Flutter source.
 *
 * The shape returned here is intentionally byte-identical to
 * `QuizCategory.fromJson(...)` in `lib/models/quiz_category.dart`. If you
 * add a field to either side, add it to the other in the same commit.
 */

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type');
header('Cache-Control: public, max-age=300'); // 5 minutes

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

if ($_SERVER['REQUEST_METHOD'] !== 'GET') {
    http_response_code(405);
    header('Allow: GET');
    echo json_encode([
        'error' => 'method_not_allowed',
        'message' => 'Only GET is supported on /categories.php',
    ]);
    exit;
}

// ── canonical catalog ─────────────────────────────────────────────────────
// MUST stay in sync with `lib/data/categories.dart`.
// `codePoint` values come from the MaterialIcons font; they are stable
// across Material versions and round-trip through `IconData(codePoint,
// fontFamily: 'MaterialIcons')`.
$categories = [
    [
        'slug'     => 'mathematics',
        'name'     => 'Mathematics',
        'questionCount' => 12,
        'iconCodePoint' => 0xe1d7, // Icons.calculate_rounded
        'colorHex' => '#FF2563EB',
        'imageUrl' => 'assets/categories/mathematics.jpg',
        'popular'  => true,
        'isNew'    => false,
        'opentdbCategoryId' => 19,
    ],
    [
        'slug'     => 'science',
        'name'     => 'Science & Nature',
        'questionCount' => 15,
        'iconCodePoint' => 0xef48, // Icons.science_rounded
        'colorHex' => '#FF10B981',
        'imageUrl' => 'assets/categories/science.jpg',
        'popular'  => true,
        'isNew'    => false,
        'opentdbCategoryId' => 17,
    ],
    [
        'slug'     => 'history',
        'name'     => 'History',
        'questionCount' => 14,
        'iconCodePoint' => 0xeb18, // Icons.history_edu_rounded
        'colorHex' => '#FFF59E0B',
        'imageUrl' => 'assets/categories/history.jpg',
        'popular'  => true,
        'isNew'    => false,
        'opentdbCategoryId' => 23,
    ],
    [
        'slug'     => 'geography',
        'name'     => 'Geography',
        'questionCount' => 11,
        'iconCodePoint' => 0xe91b, // Icons.public_rounded
        'colorHex' => '#FF8B5CF6',
        'imageUrl' => 'assets/categories/geography.jpg',
        'popular'  => false,
        'isNew'    => false,
        'opentdbCategoryId' => 22,
    ],
    [
        'slug'     => 'sports',
        'name'     => 'Sports',
        'questionCount' => 16,
        'iconCodePoint' => 0xea2b, // Icons.sports_soccer_rounded
        'colorHex' => '#FFEF4444',
        'imageUrl' => 'assets/categories/sports.jpg',
        'popular'  => true,
        'isNew'    => false,
        'opentdbCategoryId' => 21,
    ],
    [
        'slug'     => 'entertainment',
        'name'     => 'Entertainment',
        'questionCount' => 18,
        'iconCodePoint' => 0xefb6, // Icons.movie_filter_rounded
        'colorHex' => '#FFEC4899',
        'imageUrl' => 'assets/categories/entertainment.jpg',
        'popular'  => true,
        'isNew'    => false,
        'opentdbCategoryId' => 11,
    ],
    [
        'slug'     => 'art',
        'name'     => 'Art & Literature',
        'questionCount' => 13,
        'iconCodePoint' => 0xe40a, // Icons.palette_rounded
        'colorHex' => '#FF6366F1',
        'imageUrl' => 'assets/categories/art.jpg',
        'popular'  => false,
        'isNew'    => true,
        'opentdbCategoryId' => 25,
    ],
    [
        'slug'     => 'technology',
        'name'     => 'Technology',
        'questionCount' => 17,
        'iconCodePoint' => 0xe1bf, // Icons.memory_rounded
        'colorHex' => '#FF14B8A6',
        'imageUrl' => 'assets/categories/technology.jpg',
        'popular'  => false,
        'isNew'    => true,
        'opentdbCategoryId' => 18,
    ],
    [
        'slug'     => 'music',
        'name'     => 'Music',
        'questionCount' => 14,
        'iconCodePoint' => 0xe405, // Icons.music_note_rounded
        'colorHex' => '#FFEAB308',
        'imageUrl' => 'assets/categories/music.jpg',
        'popular'  => false,
        'isNew'    => true,
        'opentdbCategoryId' => 12,
    ],
    [
        'slug'     => 'general',
        'name'     => 'General Knowledge',
        'questionCount' => 20,
        'iconCodePoint' => 0xe0f0, // Icons.lightbulb_rounded
        'colorHex' => '#FF78716C',
        'imageUrl' => 'assets/categories/general.jpg',
        'popular'  => false,
        'isNew'    => true,
        'opentdbCategoryId' => 9,
    ],
];

// Compute derived filters so clients don't have to.
$popular = array_values(array_filter($categories, fn($c) => $c['popular']));
$new = array_values(array_filter($categories, fn($c) => $c['isNew']));
$totalQuestions = array_sum(array_column($categories, 'questionCount'));

http_response_code(200);
echo json_encode([
    'version'      => '1.0.0',
    'lastUpdated'  => gmdate('c'), // RFC 3339 — useful for client cache busts
    'totalQuestions' => $totalQuestions,
    'categories'   => $categories,
    'popular'      => $popular,
    'new'          => $new,
], JSON_UNESCAPED_SLASHES | JSON_PRETTY_PRINT);
