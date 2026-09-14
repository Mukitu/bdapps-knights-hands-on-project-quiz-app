import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:quiz_app/models/quiz_result.dart';
import 'package:quiz_app/models/user.dart';
import '../utils/logger.dart';

import '../models/scoreboard_entry.dart';

class FirestoreService {
  /// Collection names — kept as constants so transactional save code and
  /// reader code can't drift.
  static const String colQuizResults = 'quiz_results';
  static const String colLeaderboard = 'leaderboard';
  static const String colPublicResults = 'public_results';
  static const String colUsers = 'users';
  static const String colScoreboardLegacy = 'scoreboard';

  /// Tracks whether [Firebase.initializeApp] ever succeeded. Surfaced
  /// to callers (the splash screen, debug screens) so they can avoid
  /// surfaces that depend on remote writes.
  static bool _firebaseReady = false;
  static bool get firebaseReady => _firebaseReady;
  static void markFirebaseReady() => _firebaseReady = true;

  FirestoreService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  /// Eagerly captured Firebase Firestore handle. On production mobile
  /// builds (Android / iOS) `Firebase.initializeApp` always succeeds so
  /// this is the live instance. On web without Firebase configured this
  /// can throw `FirebaseException` — that's expected and the catch in
  /// `main.dart` already routes around it.
  final FirebaseFirestore _firestore;

  /// Convenience alias for [_firestore] used throughout this file.
  FirebaseFirestore get _db => _firestore;

  // ---------------------------------------------------------------------------
  // Legacy scoreboard methods (kept for the existing UI)
  // ---------------------------------------------------------------------------

  Future<void> saveScoreboardEntry(ScoreboardEntry entry) async {
    await _firestore
        .collection(colScoreboardLegacy)
        .doc(entry.id)
        .set(entry.toFirestore());
  }

  Future<QuerySnapshot> getGlobalScoreboard(
    DocumentSnapshot? startAfter,
    int limit, {
    String filter = 'all',
  }) async {
    // Order by XP (desc), tie-break by accuracy (desc), then submission
    // time (desc) so the very latest attempt wins when everything
    // else ties. PRD-2026-07-18 leaderboard requirement.
    Query query = _firestore
        .collection(colLeaderboard)
        .orderBy('xpEarned', descending: true)
        .orderBy('accuracy', descending: true)
        .orderBy('submittedAt', descending: true)
        .limit(limit);

    final now = DateTime.now();
    DateTime? start;
    if (filter == 'week') {
      start = DateTime(now.year, now.month, now.day - now.weekday + 1);
    } else if (filter == 'month') {
      start = DateTime(now.year, now.month, 1);
    }

    if (start != null) {
      query = query.where(
        'submittedAt',
        isGreaterThanOrEqualTo: Timestamp.fromDate(start),
      );
    }

    if (startAfter != null) {
      query = query.startAfterDocument(startAfter);
    }

    return await query.get();
  }

  /// Real-time variant of [getGlobalScoreboard]. Streams the global
  /// leaderboard in XP / accuracy / time order.
  Stream<QuerySnapshot> watchGlobalLeaderboard({
    int limit = 50,
    String filter = 'all',
  }) {
    Query query = _firestore
        .collection(colLeaderboard)
        .orderBy('xpEarned', descending: true)
        .orderBy('accuracy', descending: true)
        .orderBy('submittedAt', descending: true)
        .limit(limit);

    final now = DateTime.now();
    DateTime? start;
    if (filter == 'week') {
      start = DateTime(now.year, now.month, now.day - now.weekday + 1);
    } else if (filter == 'month') {
      start = DateTime(now.year, now.month, 1);
    }

    if (start != null) {
      query = query.where(
        'submittedAt',
        isGreaterThanOrEqualTo: Timestamp.fromDate(start),
      );
    }
    return query.snapshots();
  }

  Future<List<ScoreboardEntry>> getUserScoreboard(
    String userId, {
    String filter = 'Monthly',
  }) async {
    Query query = _firestore
        .collection(colScoreboardLegacy)
        .where('userId', isEqualTo: userId);

    final now = DateTime.now();
    if (filter == 'Daily') {
      final start = DateTime(now.year, now.month, now.day);
      query = query.where('timestamp', isGreaterThanOrEqualTo: start);
    } else if (filter == 'Monthly') {
      final start = DateTime(now.year, now.month, 1);
      query = query.where('timestamp', isGreaterThanOrEqualTo: start);
    } else if (filter == 'Yearly') {
      final start = DateTime(now.year, 1, 1);
      query = query.where('timestamp', isGreaterThanOrEqualTo: start);
    }

    final snapshot = await query.orderBy('timestamp', descending: true).get();

    return snapshot.docs.map((doc) {
      final data = doc.data() as Map<String, dynamic>;
      data['id'] = doc.id; // Include document ID in the data
      return ScoreboardEntry.fromFirestore(data);
    }).toList();
  }

  Future<int> getUserHighScore(String userId) async {
    final snapshot = await _firestore
        .collection(colScoreboardLegacy)
        .where('userId', isEqualTo: userId)
        .orderBy('correctCount', descending: true)
        .limit(1)
        .get();

    if (snapshot.docs.isNotEmpty) {
      final data = snapshot.docs.first.data();
      return data['correctCount'] as int? ?? 0;
    }
    return 0;
  }

  Future<void> updateScoreboardEntry(
    String resultId,
    ScoreboardEntry updatedResult,
  ) async {
    await _firestore
        .collection(colScoreboardLegacy)
        .doc(resultId)
        .update(updatedResult.toFirestore());
  }

  Future<void> deleteScoreboardEntry(String resultId) async {
    await _db.collection(colScoreboardLegacy).doc(resultId).delete();
  }

  // ---------------------------------------------------------------------------
  // User profile
  // ---------------------------------------------------------------------------

  Future<void> saveUserProfile(User user) async {
    final userRef = _db.collection(colUsers).doc(user.uid);
    final userDoc = await userRef.get();

    if (userDoc.exists) {
      await userRef.update(user.toMap());
    } else {
      await userRef.set(user.toMap());
    }
  }

  Future<User?> getUserProfile(String userId) async {
    final doc = await _db.collection(colUsers).doc(userId).get();
    if (doc.exists && doc.data() != null) {
      return User.fromMap(doc.data()!, userId);
    }
    return null;
  }

  /// Try the phone-keyed doc first, then fall back to the legacy
  /// device-keyed doc. Lets returning installs that were keyed by
  /// device id before the device-based-profile rollout keep finding
  /// their profile even if the phone-keyed write hasn't fired yet.
  Future<User?> getUserProfilePreferringPhone(
    String phone,
    String fallbackId,
  ) async {
    final phoneTrimmed = phone.trim();
    final phonesToTry = <String>{
      if (phoneTrimmed.isNotEmpty) phoneTrimmed,
      _canonicalPhoneDocId(phoneTrimmed),
    };
    for (final id in phonesToTry) {
      final doc = await _db.collection(colUsers).doc(id).get();
      if (doc.exists && doc.data() != null) {
        return User.fromMap(doc.data()!, id);
      }
    }
    if (fallbackId.isNotEmpty && fallbackId != phoneTrimmed) {
      return getUserProfile(fallbackId);
    }
    return null;
  }

  Future<void> updateUserProfile(User profile) async {
    final userRef = _db.collection(colUsers).doc(profile.uid);
    await userRef.set(profile.toMap(), SetOptions(merge: true));
  }

  /// Mirror the bdapps subscription state to the user's Firestore document.
  ///
  /// Writes only the three bdapps fields (`phoneNumber`, `subscriberId`,
  /// `subscriptionStatus`). Never touches other profile fields (level, xp,
  /// achievements, etc.) — uses `SetOptions(merge: true)` so coexistence
  /// with the rest of the document is guaranteed.
  ///
  /// Sentinel semantics:
  ///   * `''` (empty string) explicitly clears the field on the document.
  ///   * `null` means "do not touch this field".
  ///
  /// Callers that want to distinguish "skip" from "clear" pass `null`.
  /// Callers that want to clear a previously-written value pass `''`.
  Future<void> updateUserSubscriptionFields({
    required String uid,
    String? phoneNumber,
    String? subscriberId,
    String? subscriptionStatus,
  }) async {
    final payload = <String, dynamic>{
      'phoneNumber': ?phoneNumber,
      'subscriberId': ?subscriberId,
      'subscriptionStatus': ?subscriptionStatus,
    };
    AppLogger.info(
      'firestore.updateUserSubscriptionFields → uid=$uid '
      'keys=${payload.keys.toList()} '
      'subscriptionStatus=${subscriptionStatus ?? "skip"}',
    );
    if (payload.isEmpty) {
      AppLogger.warn(
        'firestore.updateUserSubscriptionFields → empty payload, no-op '
        '(uid=$uid). Phone/subId/status were all null.',
      );
      return;
    }
    final ref = _db.collection(colUsers).doc(uid);
    try {
      await ref.set(payload, SetOptions(merge: true));
      AppLogger.info(
        'firestore.updateUserSubscriptionFields ← write OK (uid=$uid, '
        'keys=${payload.keys.toList()})',
      );
    } catch (e, st) {
      AppLogger.error(
        'firestore.updateUserSubscriptionFields ← write FAILED '
        '(uid=$uid, keys=${payload.keys.toList()})',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }

  /// Real-time profile stream for a user — emits `null` until the first doc
  /// arrives, then a fresh `User` on every change.
  Stream<User?> watchUserProfile(String userId) {
    return _firestore
        .collection(colUsers)
        .doc(userId)
        .snapshots()
        .map(
          (snap) => snap.exists && snap.data() != null
              ? User.fromMap(snap.data()!, userId)
              : null,
        );
  }

  // ---------------------------------------------------------------------------
  // Quiz results, leaderboard, public share
  // ---------------------------------------------------------------------------

  Future<DocumentSnapshot> getQuizResult(String quizRunId) {
    return _db.collection(colQuizResults).doc(quizRunId).get();
  }

  Future<DocumentSnapshot> getPublicResult(String quizRunId) {
    return _db.collection(colPublicResults).doc(quizRunId).get();
  }

  /// Returns the rank (1-based) of the given user in the global leaderboard
  /// ordered by XP. Returns null if the user is not on the board yet.
  ///
  /// Ranking rule (PRD-2026-07-18):
  ///   1. Highest XP wins.
  ///   2. Tie-break: highest accuracy wins.
  Future<int?> getRankForUser(String userId) async {
    final snapshot = await _firestore
        .collection(colLeaderboard)
        .where('userId', isEqualTo: userId)
        .orderBy('xpEarned', descending: true)
        .orderBy('accuracy', descending: true)
        .orderBy('submittedAt', descending: true)
        .limit(1)
        .get();

    if (snapshot.docs.isEmpty) return null;
    final myDoc = snapshot.docs.first;
    final xp = (myDoc.data()['xpEarned'] as num?)?.toInt() ?? 0;
    final accuracy = (myDoc.data()['accuracy'] as num?)?.toDouble() ?? 0.0;
    // Count everyone strictly above me on XP.
    final above = await _firestore
        .collection(colLeaderboard)
        .where('xpEarned', isGreaterThan: xp)
        .get();
    // Same XP but lower accuracy → I beat them.
    final tiesWorseAccuracy = await _firestore
        .collection(colLeaderboard)
        .where('xpEarned', isEqualTo: xp)
        .where('accuracy', isLessThan: accuracy)
        .get();
    // Same XP and accuracy → earlier submission loses.
    final submittedAt = myDoc.data()['submittedAt'] as Timestamp?;
    int sameXpAndAccuracyLosers = 0;
    if (submittedAt != null) {
      final tiesSame = await _firestore
          .collection(colLeaderboard)
          .where('xpEarned', isEqualTo: xp)
          .where('accuracy', isEqualTo: accuracy)
          .where('submittedAt', isLessThan: submittedAt)
          .get();
      sameXpAndAccuracyLosers = tiesSame.docs.length;
    }
    return above.docs.length +
        tiesWorseAccuracy.docs.length +
        sameXpAndAccuracyLosers +
        1;
  }

  /// Watch a user's public-shareable result in real-time.
  Stream<DocumentSnapshot> watchPublicResult(String quizRunId) {
    return _db.collection(colPublicResults).doc(quizRunId).snapshots();
  }

  /// Atomically write the quiz result + leaderboard mirror + public share
  /// doc + user aggregate update. This is the **single writer** for new
  /// results — any caller (Play Again, retry, network blip) that happens
  /// to invoke save with the same `quizRunId` will hit the idempotency
  /// check and become a no-op.
  ///
  /// Returns `true` if the write actually happened, `false` if it was a
  /// duplicate (already saved).
  ///
  /// Writes the full PRD-2026-07-18 surface on the user document:
  ///   * quiz aggregates (level, xp, score, accuracy, streak)
  ///   * `categoryStats.<category>` = { completed, correct, wrong,
  ///                                    accuracy, xpEarned }
  ///   * coins  (in-app currency)
  ///   * `achievementList` (unlocked badges)
  ///   * `recentResults`  (capped at the last 10 runs)
  ///   * `selectedAvatar`, `handle`, `displayName`
  ///   * `subscriptionStatus`, `phoneNumber`, `subscriberId`
  ///   * `joinedAt` (first successful save)
  Future<bool> saveQuizResultTransactional({
    required QuizResult result,
    required User currentUser,
  }) async {
    bool wrote = false;
    await _db.runTransaction<bool>((tx) async {
      final existing = await tx.get(
        _db.collection(colQuizResults).doc(result.quizRunId),
      );
      if (existing.exists) {
        wrote = false;
        return false;
      }

      final userRef = _db.collection(colUsers).doc(currentUser.uid);

      // Read current user so we can compute aggregates atomically.
      final userSnap = await tx.get(userRef);
      final previous = userSnap.exists && userSnap.data() != null
          ? User.fromMap(userSnap.data()!, currentUser.uid)
          : currentUser;

      final newTotal = previous.totalQuizCompleted + 1;
      final newCorrect = previous.correctAnswers + result.correctCount;
      final newWrong = previous.wrongAnswers + result.wrongCount;
      final newXp = previous.xpPoints + result.xpEarned;
      final newScore = previous.totalScore + result.score;
      final newAverage = newScore / newTotal;
      final newAccuracy = newTotal == 0
          ? 0.0
          : newCorrect / (newCorrect + newWrong);
      final newLevel = User.levelFromXp(newXp);

      // Streak logic: if the user already played today, keep; otherwise bump
      // current streak by 1 and update longest if needed.
      final now = DateTime.now();
      final isSameDay =
          previous.lastPlayedAt != null &&
          previous.lastPlayedAt!.year == now.year &&
          previous.lastPlayedAt!.month == now.month &&
          previous.lastPlayedAt!.day == now.day;
      final isYesterday =
          previous.lastPlayedAt != null &&
          now.difference(previous.lastPlayedAt!).inHours < 36 &&
          !isSameDay;
      final newCurrentStreak = isSameDay
          ? previous.currentStreak
          : isYesterday
          ? previous.currentStreak + 1
          : 1;
      final newLongestStreak = newCurrentStreak > previous.longestStreak
          ? newCurrentStreak
          : previous.longestStreak;

      // Best category: pick whichever has the highest cumulative accuracy.
      String? newBestCategory = previous.bestCategory;
      final prevBestName = previous.bestCategory;
      final prevBestAccuracy = _categoryAccuracy(previous, prevBestName);
      final thisCategoryAccuracy = result.accuracy;
      if (prevBestName == null) {
        newBestCategory = result.categoryName;
      } else if (result.categoryName == prevBestName) {
        // Same category — re-evaluate with the new run included.
        final totalQ =
            _categoryQuestionCount(previous, prevBestName) +
            result.totalQuestions;
        final correctQ =
            _categoryCorrectCount(previous, prevBestName) + result.correctCount;
        final accuracy = totalQ == 0 ? 0.0 : correctQ / totalQ;
        if (accuracy >= prevBestAccuracy) {
          newBestCategory = prevBestName;
        }
      } else if (thisCategoryAccuracy > prevBestAccuracy) {
        newBestCategory = result.categoryName;
      }

      // -------------------------------------------------------------------------
      // Per-category aggregate map: { category -> {completed, correct, wrong,
      //   accuracy, xpEarned} }. We also keep the legacy {total, correct}
      //   keys so the read-side helpers in `_categoryAccuracy` et al still
      //   understand the document.
      final catStatsRaw = Map<String, Map<String, num>>.from(
        previous.categoryStats,
      );
      final cur = Map<String, num>.from(
        catStatsRaw[result.categoryName] ?? const <String, num>{},
      );
      final completedBefore = (cur['completed'] ?? (cur['total'] ?? 0)).toInt();
      final correctBefore = (cur['correct'] ?? 0).toInt();
      final wrongBefore = (cur['wrong'] ?? 0).toInt();
      final xpBefore = (cur['xpEarned'] ?? 0).toInt();
      final newCompleted = completedBefore + 1;
      final newCatCorrect = correctBefore + result.correctCount;
      final newCatWrong =
          wrongBefore + (result.wrongCount + result.skippedCount);
      final newCatXp = xpBefore + result.xpEarned;
      final catAcc = (newCatCorrect + newCatWrong) == 0
          ? 0.0
          : newCatCorrect / (newCatCorrect + newCatWrong);
      catStatsRaw[result.categoryName] = <String, num>{
        'completed': newCompleted,
        'correct': newCatCorrect,
        'wrong': newCatWrong,
        'accuracy': catAcc,
        'xpEarned': newCatXp,
        // Legacy twin keys so the existing reader helpers keep working
        // untouched.
        'total': newCompleted * result.totalQuestions,
      };

      // Coins: 1 per correct answer, +5 bonus for a clean run. The
      // previous implementation didn't track coins at all; this is the
      // first release that surfaces them.
      final cleanBonus = result.wrongCount == 0 && result.skippedCount == 0
          ? 5
          : 0;
      final newCoins = previous.coins + result.correctCount + cleanBonus;

      // Achievement resolution.
      final newAchievements = List<String>.from(previous.achievementList);
      final newlyUnlocked = _evaluateAchievements(
        previous: previous,
        newTotal: newTotal,
        newCorrect: newCorrect,
        newWrong: newWrong,
        newAccuracy: newAccuracy,
        newXp: newXp,
        newLevel: newLevel,
        newCurrentStreak: newCurrentStreak,
        newLongestStreak: newLongestStreak,
        currentList: newAchievements,
        isPremium:
            previous.isPremium ||
                previous.subscriptionStatus == 'REGISTERED' ||
                previous.subscriptionStatus == 'INITIAL CHARGING PENDING',
      );

      // Recent results: keep the latest 10 (newest first).
      final newRef = RecentResultRef(
        quizRunId: result.quizRunId,
        categoryName: result.categoryName,
        score: result.score,
        xpEarned: result.xpEarned,
        correctCount: result.correctCount,
        totalQuestions: result.totalQuestions,
        accuracy: result.accuracy,
        submittedAt: now,
      );
      final recent = <RecentResultRef>[newRef];
      for (final r in previous.recentResults) {
        if (r.quizRunId == newRef.quizRunId) continue;
        recent.add(r);
        if (recent.length >= 10) break;
      }

      // -------------------------------------------------------------------------
      // Writes: 3 collection docs + user doc.
      tx.set(
        _db.collection(colQuizResults).doc(result.quizRunId),
        result.toFirestore(),
      );
      tx.set(
        _db.collection(colLeaderboard).doc(result.quizRunId),
        result.toLeaderboardFirestore(rank: 0),
      );
      tx.set(
        _db.collection(colPublicResults).doc(result.quizRunId),
        result.toPublicFirestore(),
      );

      final categoryStatsAsFirestore = <String, dynamic>{};
      catStatsRaw.forEach((category, inner) {
        categoryStatsAsFirestore[category] = inner;
      });

      tx.update(userRef, {
        'totalQuizCompleted': newTotal,
        'correctAnswers': newCorrect,
        'wrongAnswers': newWrong,
        'xpPoints': newXp,
        'totalScore': newScore,
        'averageScore': newAverage,
        'accuracy': newAccuracy,
        'level': newLevel,
        'currentStreak': newCurrentStreak,
        'longestStreak': newLongestStreak,
        'bestCategory': newBestCategory,
        'lastPlayedAt': Timestamp.fromDate(now),
        'categoryStats': categoryStatsAsFirestore,
        'achievementList': newlyUnlocked,
        'achievementCount': newlyUnlocked.length,
        'coins': newCoins,
        'recentResults': recent.map((r) => r.toMap()).toList(growable: false),
        // Persist the joinedAt on first save only.
        if (previous.joinedAt == null) 'joinedAt': Timestamp.fromDate(now),
      });

      wrote = true;
      return true;
    });
    return wrote;
  }

  // ---------------------------------------------------------------------------
  // Misc
  // ---------------------------------------------------------------------------

  Future<void> saveGeneratedQuiz(
    String category,
    List<dynamic> questionsJson,
  ) async {
    await _db.collection('generated_quizzes').add({
      'category': category,
      'questions': questionsJson,
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  // ---------------------------------------------------------------------------
  // Private helpers
  // ---------------------------------------------------------------------------

  static double _categoryAccuracy(User user, String? category) {
    if (category == null) return 0;
    final stats = user.categoryStats;
    if (stats.isEmpty) return 0;
    final c = stats[category];
    if (c == null) return 0;
    final total = c['total']?.toInt() ?? 0;
    final correct = c['correct']?.toInt() ?? 0;
    return total == 0 ? 0.0 : correct / total;
  }

  static int _categoryQuestionCount(User user, String category) {
    final stats = user.categoryStats;
    if (stats.isEmpty) return 0;
    final c = stats[category];
    return c?['total']?.toInt() ?? 0;
  }

  static int _categoryCorrectCount(User user, String category) {
    final stats = user.categoryStats;
    if (stats.isEmpty) return 0;
    final c = stats[category];
    return c?['correct']?.toInt() ?? 0;
  }

  /// Pure achievement resolution. Returns the input list mutated with
  /// any new ids whose unlock predicate now evaluates to true. The set
  /// is bounded so deterministic-test input stays predictable.
  static List<String> _evaluateAchievements({
    required User previous,
    required int newTotal,
    required int newCorrect,
    required int newWrong,
    required double newAccuracy,
    required int newXp,
    required int newLevel,
    required int newCurrentStreak,
    required int newLongestStreak,
    required List<String> currentList,
    required bool isPremium,
  }) {
    final out = List<String>.from(currentList);
    void unlock(String id) {
      if (!out.contains(id)) out.add(id);
    }

    if (newTotal >= 50) unlock('quiz_master');
    if (newLongestStreak >= 7 || newCurrentStreak >= 7) unlock('streak_7');
    if (newAccuracy >= 0.9 && (newCorrect + newWrong) > 0) {
      unlock('accuracy_king');
    }
    if (newLevel >= 10) unlock('top_performer');
    if (isPremium) unlock('premium_member');
    if (newXp >= 1000) unlock('first_1k_xp');
    if (newCorrect >= 100) unlock('century_correct');
    return out;
  }

  /// Convert a phone string into a doc-id-safe form. Used by the
  /// "device-based profile" migration so the phone is always safe to
  /// use as a Firestore doc id.
  static String _canonicalPhoneDocId(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return raw.trim();
    return digits;
  }
}
