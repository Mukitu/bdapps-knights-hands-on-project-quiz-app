class User {
  final String uid;
  final String? displayName;
  final String email;
  final String? bio;

  // Old fields
  final String? rank;
  final int score;
  final DateTime? createdAt;

  // New Premium AI Identity Card fields
  final int level;
  final int xpPoints;
  final double accuracy;
  final double quizSpeed; // seconds per question
  final int totalQuizCompleted;
  final int correctAnswers;
  final int wrongAnswers;
  final int currentStreak;
  final int longestStreak;
  final int achievementCount;
  final bool isPremium;
  final int globalRank;

  // New aggregate fields for Quiz→Profile auto-update
  final int totalScore;
  final double averageScore;
  final String? bestCategory;
  final DateTime? lastPlayedAt;

  // bdapps subscription mirror — populated by SubscriptionProvider when
  // reading from the Firestore user document. Phone is stored in
  // E.164/local form (e.g. "88018XXXXXXXX" or "018XXXXXXXXX"); the
  // device-level mobile number is the canonical Firestore doc id.
  final String? phoneNumber;
  final String? subscriberId;
  final String? subscriptionStatus;

  // Device-based identity. Phone number is the user id. We keep the
  // legacy anonymous device uid as a field purely so the writer does not
  // overwrite an existing profile keyed by device id until we have a
  // phone — `uid` is the Firestore doc id, `deviceUid` is the previous
  // key for graceful migration.
  final String? deviceUid;

  // Material-3 profile additions (PRD-2026-07-18 — Device Based Profile)
  /// In-app coins / wallet balance. XP and coins are independent
  /// counters; XP is gamification, coins are awarded on quiz finish.
  final int coins;

  /// Persisted avatar identifier (asset path or Material codepoint);
  /// the UI looks up an emoji / asset for this id.
  final String? selectedAvatar;

  /// Persisted human-friendly display name (separate from `displayName`
  /// so the existing field semantics stay compatible).
  final String? handle;

  /// When the user joined. Rendered in the "Joined" pill on profile.
  final DateTime? joinedAt;

  /// Per-category aggregate map (legacy: `{ <category>: { total, correct } }`).
  /// Newer writer also stores per-category XP/accuracy in the same map
  /// (see `categoryProgress` alias below).
  final Map<String, Map<String, num>> categoryStats;

  /// Achievement ids unlocked by the user.
  final List<String> achievementList;

  /// Cached recent quiz results — newest first, max 10.
  final List<RecentResultRef> recentResults;

  User({
    required this.uid,
    this.displayName,
    required this.email,
    this.bio,
    this.rank,
    this.score = 0,
    this.createdAt,
    this.level = 1,
    this.xpPoints = 0,
    this.accuracy = 0.0,
    this.quizSpeed = 0.0,
    this.totalQuizCompleted = 0,
    this.correctAnswers = 0,
    this.wrongAnswers = 0,
    this.currentStreak = 0,
    this.longestStreak = 0,
    this.achievementCount = 0,
    this.isPremium = false,
    this.globalRank = 0,
    this.totalScore = 0,
    this.averageScore = 0.0,
    this.bestCategory,
    this.lastPlayedAt,
    this.phoneNumber,
    this.subscriberId,
    this.subscriptionStatus,
    this.deviceUid,
    this.coins = 0,
    this.selectedAvatar,
    this.handle,
    this.joinedAt,
    this.categoryStats = const <String, Map<String, num>>{},
    this.achievementList = const <String>[],
    this.recentResults = const <RecentResultRef>[],
  });

  /// Total XP required to reach the next level (Level * 1000 XP)
  int get xpForNextLevel => level * 1000;

  /// Progress (0.0 - 1.0) to next level
  double get levelProgress {
    final required = xpForNextLevel;
    if (required == 0) return 0.0;
    return (xpPoints / required).clamp(0.0, 1.0);
  }

  /// Pure function: returns the level implied by a given XP amount.
  static int levelFromXp(int xp) {
    if (xp <= 0) return 1;
    // Quadratic-style growth: level N requires ~1000 * sqrt(N) XP.
    // Solving N for XP: N = ((XP / 1000) ^ 2 + 1) rounded down.
    final level = ((xp / 1000) * (xp / 1000) + 1).floor();
    return level < 1 ? 1 : level;
  }

  /// Member-since formatted. Defensive — clamps any out-of-range
  /// `month` value (corrupted date string, malformed JSON, future
  /// dates with timezone offset glitches) so the profile page never
  /// crashes with a [RangeError] from the months array lookup.
  String get memberSince {
    final src = joinedAt ?? createdAt;
    if (src == null) return 'New Member';
    final months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    // DateTime.month is documented to be 1..12; the local field is
    // already clamped by DateTime itself, but a corrupt serialised
    // value (negative, > 12) could land here. Guard against it.
    var monthIdx = src.month - 1;
    if (monthIdx < 0) monthIdx = 0;
    if (monthIdx >= months.length) monthIdx = months.length - 1;
    return '${months[monthIdx]} ${src.year}';
  }

  factory User.fromMap(Map<String, dynamic> data, [String? documentId]) {
    final totalQ = data['totalQuizCompleted'] ?? 0;
    final correctA = data['correctAnswers'] ?? 0;
    return User(
      uid: documentId ?? data['uid'] ?? data['id'] ?? '',
      displayName: data['displayName'],
      email: data['email'] ?? '',
      bio: data['bio'],
      rank: data['rank'],
      score: data['score'] ?? 0,
      createdAt: _parseDate(data['createdAt']),
      level: data['level'] ?? 1,
      xpPoints: data['xpPoints'] ?? 0,
      accuracy: (data['accuracy'] ?? 0.0).toDouble(),
      quizSpeed: (data['quizSpeed'] ?? 0.0).toDouble(),
      totalQuizCompleted: totalQ,
      correctAnswers: correctA,
      wrongAnswers: data['wrongAnswers'] ?? 0,
      currentStreak: data['currentStreak'] ?? 0,
      longestStreak: data['longestStreak'] ?? 0,
      achievementCount: data['achievementCount'] ?? 0,
      isPremium: data['isPremium'] ?? false,
      globalRank: data['globalRank'] ?? 0,
      totalScore: data['totalScore'] ?? data['score'] ?? 0,
      averageScore:
          (data['averageScore'] as num?)?.toDouble() ??
          (totalQ == 0 ? 0.0 : (data['score'] ?? 0) / totalQ),
      bestCategory: data['bestCategory'] as String?,
      lastPlayedAt: _parseDate(data['lastPlayedAt']),
      phoneNumber: data['phoneNumber']?.toString(),
      subscriberId: data['subscriberId']?.toString(),
      subscriptionStatus: data['subscriptionStatus']?.toString(),
      deviceUid: data['deviceUid']?.toString(),
      coins: data['coins'] ?? 0,
      selectedAvatar: data['selectedAvatar']?.toString(),
      handle: data['handle']?.toString(),
      joinedAt: _parseDate(data['joinedAt']),
      categoryStats: _parseCategoryStats(data['categoryStats']),
      achievementList: _parseAchievementList(data['achievementList']),
      recentResults: _parseRecentResults(data['recentResults']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'displayName': displayName,
      'email': email,
      'bio': bio,
      'rank': rank,
      'score': score,
      if (createdAt != null) 'createdAt': createdAt?.toIso8601String(),
      'level': level,
      'xpPoints': xpPoints,
      'accuracy': accuracy,
      'quizSpeed': quizSpeed,
      'totalQuizCompleted': totalQuizCompleted,
      'correctAnswers': correctAnswers,
      'wrongAnswers': wrongAnswers,
      'currentStreak': currentStreak,
      'longestStreak': longestStreak,
      'achievementCount': achievementCount,
      'isPremium': isPremium,
      'globalRank': globalRank,
      'totalScore': totalScore,
      'averageScore': averageScore,
      'bestCategory': bestCategory,
      'lastPlayedAt': lastPlayedAt?.toIso8601String(),
      'phoneNumber': phoneNumber,
      'subscriberId': subscriberId,
      'subscriptionStatus': subscriptionStatus,
      if (deviceUid != null) 'deviceUid': deviceUid,
      'coins': coins,
      if (selectedAvatar != null) 'selectedAvatar': selectedAvatar,
      if (handle != null) 'handle': handle,
      if (joinedAt != null) 'joinedAt': joinedAt?.toIso8601String(),
      'categoryStats': _categoryStatsToMap(categoryStats),
      'achievementList': achievementList,
      'recentResults': recentResults
          .map((r) => r.toMap())
          .toList(growable: false),
    };
  }

  User copyWith({
    String? uid,
    String? displayName,
    String? email,
    String? bio,
    String? rank,
    int? score,
    DateTime? createdAt,
    int? level,
    int? xpPoints,
    double? accuracy,
    double? quizSpeed,
    int? totalQuizCompleted,
    int? correctAnswers,
    int? wrongAnswers,
    int? currentStreak,
    int? longestStreak,
    int? achievementCount,
    bool? isPremium,
    int? globalRank,
    int? totalScore,
    double? averageScore,
    String? bestCategory,
    DateTime? lastPlayedAt,
    String? phoneNumber,
    String? subscriberId,
    String? subscriptionStatus,
    String? deviceUid,
    int? coins,
    String? selectedAvatar,
    String? handle,
    DateTime? joinedAt,
    Map<String, Map<String, num>>? categoryStats,
    List<String>? achievementList,
    List<RecentResultRef>? recentResults,
  }) {
    return User(
      uid: uid ?? this.uid,
      displayName: displayName ?? this.displayName,
      email: email ?? this.email,
      bio: bio ?? this.bio,
      rank: rank ?? this.rank,
      score: score ?? this.score,
      createdAt: createdAt ?? this.createdAt,
      level: level ?? this.level,
      xpPoints: xpPoints ?? this.xpPoints,
      accuracy: accuracy ?? this.accuracy,
      quizSpeed: quizSpeed ?? this.quizSpeed,
      totalQuizCompleted: totalQuizCompleted ?? this.totalQuizCompleted,
      correctAnswers: correctAnswers ?? this.correctAnswers,
      wrongAnswers: wrongAnswers ?? this.wrongAnswers,
      currentStreak: currentStreak ?? this.currentStreak,
      longestStreak: longestStreak ?? this.longestStreak,
      achievementCount: achievementCount ?? this.achievementCount,
      isPremium: isPremium ?? this.isPremium,
      globalRank: globalRank ?? this.globalRank,
      totalScore: totalScore ?? this.totalScore,
      averageScore: averageScore ?? this.averageScore,
      bestCategory: bestCategory ?? this.bestCategory,
      lastPlayedAt: lastPlayedAt ?? this.lastPlayedAt,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      subscriberId: subscriberId ?? this.subscriberId,
      subscriptionStatus: subscriptionStatus ?? this.subscriptionStatus,
      deviceUid: deviceUid ?? this.deviceUid,
      coins: coins ?? this.coins,
      selectedAvatar: selectedAvatar ?? this.selectedAvatar,
      handle: handle ?? this.handle,
      joinedAt: joinedAt ?? this.joinedAt,
      categoryStats: categoryStats ?? this.categoryStats,
      achievementList: achievementList ?? this.achievementList,
      recentResults: recentResults ?? this.recentResults,
    );
  }
}

// ---------------------------------------------------------------------------
// Free-standing helpers — kept top-level so they are easy to find.
// ---------------------------------------------------------------------------

DateTime? _parseDate(dynamic raw) {
  if (raw == null) return null;
  if (raw is String) return DateTime.tryParse(raw);
  if (raw.runtimeType.toString() == 'Timestamp') {
    try {
      return (raw as dynamic).toDate() as DateTime;
    } catch (_) {
      return null;
    }
  }
  return null;
}

Map<String, Map<String, num>> _parseCategoryStats(dynamic raw) {
  if (raw is! Map) return <String, Map<String, num>>{};
  final out = <String, Map<String, num>>{};
  raw.forEach((key, value) {
    if (value is Map) {
      final inner = <String, num>{};
      value.forEach((k, v) {
        if (v is num) inner[k.toString()] = v;
      });
      out[key.toString()] = inner;
    }
  });
  return out;
}

List<String> _parseAchievementList(dynamic raw) {
  if (raw is List) {
    return raw.map((e) => e.toString()).toList(growable: false);
  }
  return const <String>[];
}

List<RecentResultRef> _parseRecentResults(dynamic raw) {
  if (raw is List) {
    return raw
        .whereType<Map>()
        .map((m) {
          try {
            return RecentResultRef.fromMap(Map<String, dynamic>.from(m));
          } catch (_) {
            return null;
          }
        })
        .whereType<RecentResultRef>()
        .toList(growable: false);
  }
  return const <RecentResultRef>[];
}

Map<String, dynamic> _categoryStatsToMap(Map<String, Map<String, num>> stats) {
  final out = <String, dynamic>{};
  stats.forEach((category, inner) {
    out[category] = inner.map((k, v) => MapEntry(k, v));
  });
  return out;
}

/// Lightweight reference to a single quiz run kept on the user doc
/// for the redesigned "Recent Quiz History" UI. Avoids pulling the full
/// `quiz_results` collection for every profile render.
class RecentResultRef {
  final String quizRunId;
  final String categoryName;
  final int score;
  final int xpEarned;
  final int correctCount;
  final int totalQuestions;
  final double accuracy;
  final DateTime submittedAt;

  const RecentResultRef({
    required this.quizRunId,
    required this.categoryName,
    required this.score,
    required this.xpEarned,
    required this.correctCount,
    required this.totalQuestions,
    required this.accuracy,
    required this.submittedAt,
  });

  Map<String, dynamic> toMap() => {
    'quizRunId': quizRunId,
    'categoryName': categoryName,
    'score': score,
    'xpEarned': xpEarned,
    'correctCount': correctCount,
    'totalQuestions': totalQuestions,
    'accuracy': accuracy,
    'submittedAt': submittedAt.toIso8601String(),
  };

  factory RecentResultRef.fromMap(Map<String, dynamic> data) {
    return RecentResultRef(
      quizRunId: data['quizRunId']?.toString() ?? '',
      categoryName: data['categoryName']?.toString() ?? '',
      score: (data['score'] as num?)?.toInt() ?? 0,
      xpEarned: (data['xpEarned'] as num?)?.toInt() ?? 0,
      correctCount: (data['correctCount'] as num?)?.toInt() ?? 0,
      totalQuestions: (data['totalQuestions'] as num?)?.toInt() ?? 0,
      accuracy: (data['accuracy'] as num?)?.toDouble() ?? 0.0,
      submittedAt:
          _parseDate(data['submittedAt']) ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}
