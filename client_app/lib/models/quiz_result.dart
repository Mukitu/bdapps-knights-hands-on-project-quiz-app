import 'question.dart';

class QuizResult {
  /// Unique id for a single quiz "run". Generated when `startQuiz()` is
  /// called and reused until a brand-new quiz is started. Used as the
  /// idempotency key for Firestore writes so Play Again can't duplicate.
  final String quizRunId;

  final String? id; // Firestore document ID
  final String userId;
  final String userName;
  final String categoryName;
  final String difficulty; // easy / medium / hard
  final int totalQuestions;
  final int correctCount;
  final int wrongCount;
  final int score; // points
  final int xpEarned;
  final double accuracy; // 0.0 – 1.0
  final DateTime quizTime; // when the quiz started
  final DateTime submittedAt; // when the user finished
  final List<int?> selectedAnswers; // null = skipped / timed-out
  final List<Question> questions;

  const QuizResult({
    required this.quizRunId,
    this.id,
    required this.userId,
    required this.userName,
    required this.categoryName,
    required this.difficulty,
    required this.totalQuestions,
    required this.correctCount,
    required this.wrongCount,
    required this.score,
    required this.xpEarned,
    required this.accuracy,
    required this.quizTime,
    required this.submittedAt,
    required this.selectedAnswers,
    required this.questions,
  });

  /// Convenience constructor used by [QuizProvider.get result] so the
  /// QuizProvider doesn't have to thread every field through individually.
  factory QuizResult.fromQuizState({
    required String quizRunId,
    required String userId,
    required String userName,
    required String categoryName,
    required String difficulty,
    required int totalQuestions,
    required int correctCount,
    required int wrongCount,
    required int score,
    required int xpEarned,
    required DateTime quizTime,
    required DateTime submittedAt,
    required List<int?> selectedAnswers,
    required List<Question> questions,
  }) {
    return QuizResult(
      quizRunId: quizRunId,
      userId: userId,
      userName: userName,
      categoryName: categoryName,
      difficulty: difficulty,
      totalQuestions: totalQuestions,
      correctCount: correctCount,
      wrongCount: wrongCount,
      score: score,
      xpEarned: xpEarned,
      accuracy: totalQuestions == 0 ? 0 : correctCount / totalQuestions,
      quizTime: quizTime,
      submittedAt: submittedAt,
      selectedAnswers: selectedAnswers,
      questions: questions,
    );
  }

  int get skippedCount => selectedAnswers.where((a) => a == null).length;

  /// Map that gets written to `quiz_results/{quizRunId}`.
  Map<String, dynamic> toFirestore() {
    return {
      'quizRunId': quizRunId,
      'userId': userId,
      'userName': userName,
      'categoryName': categoryName,
      'difficulty': difficulty,
      'totalQuestions': totalQuestions,
      'correctCount': correctCount,
      'wrongCount': wrongCount,
      'score': score,
      'xpEarned': xpEarned,
      'accuracy': accuracy,
      'quizTime': quizTime,
      'submittedAt': submittedAt,
      'selectedAnswers': selectedAnswers,
    };
  }

  /// Lighter payload for `public_results/{quizRunId}` — no internal question
  /// details, no PII beyond display name.
  Map<String, dynamic> toPublicFirestore() {
    return {
      'quizRunId': quizRunId,
      'userName': userName,
      'categoryName': categoryName,
      'difficulty': difficulty,
      'totalQuestions': totalQuestions,
      'correctCount': correctCount,
      'wrongCount': wrongCount,
      'score': score,
      'xpEarned': xpEarned,
      'accuracy': accuracy,
      'submittedAt': submittedAt,
      'generatedAt': DateTime.now(),
    };
  }

  /// Payload for the denormalized `leaderboard/{quizRunId}` doc.
  Map<String, dynamic> toLeaderboardFirestore({required int rank}) {
    return {
      'quizRunId': quizRunId,
      'userId': userId,
      'userName': userName,
      'categoryName': categoryName,
      'difficulty': difficulty,
      'totalQuestions': totalQuestions,
      'correctCount': correctCount,
      'wrongCount': wrongCount,
      'score': score,
      'xpEarned': xpEarned,
      'accuracy': accuracy,
      'submittedAt': submittedAt,
      'rank': rank,
    };
  }

  factory QuizResult.fromFirestore(Map<String, dynamic> data) {
    final total = data['totalQuestions'] ?? 0;
    final correct = data['correctCount'] ?? 0;
    return QuizResult(
      quizRunId: data['quizRunId'] ?? data['id'] ?? '',
      id: data['id'] as String?,
      userId: data['userId'] ?? '',
      userName: data['userName'] ?? 'Anonymous',
      categoryName: data['categoryName'] ?? 'General Knowledge',
      difficulty: data['difficulty'] ?? 'medium',
      totalQuestions: total,
      correctCount: correct,
      wrongCount: data['wrongCount'] ?? 0,
      score: data['score'] ?? 0,
      xpEarned: data['xpEarned'] ?? 0,
      accuracy:
          (data['accuracy'] as num?)?.toDouble() ??
          (total == 0 ? 0.0 : correct / total),
      quizTime: _parseDate(data['quizTime']) ?? DateTime.now(),
      submittedAt: _parseDate(data['submittedAt']) ?? DateTime.now(),
      selectedAnswers: List<int?>.from(data['selectedAnswers'] ?? []),
      questions: const [], // questions are not stored in Firestore
    );
  }

  static DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    if (value is String) return DateTime.tryParse(value);
    try {
      // Firestore Timestamp
      return (value as dynamic).toDate();
    } catch (_) {
      return null;
    }
  }
}
