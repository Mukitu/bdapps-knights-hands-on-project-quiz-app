import 'package:quiz_app/data/categories.dart';
import 'package:quiz_app/models/question.dart';
import 'package:quiz_app/models/quiz_category.dart';
import 'package:quiz_app/models/quiz_result.dart';
import 'package:quiz_app/models/user.dart';
import 'package:quiz_app/services/ai_service.dart';
import 'package:quiz_app/services/api_client.dart';
import 'package:quiz_app/services/firestore_service.dart';

/// Repository for fetching quiz questions.
///
/// Strategy:
///   1. Try to generate questions with Gemini 2.5 Flash for the chosen
///      category (richer content, AI-tuned, includes explanation field).
///   2. If AI generation fails for any reason (no key, network, quota,
///      malformed response), transparently fall back to the existing
///      OpenTriviaDB-based [ApiClient].
///   3. As a final safety net, return an empty list and let the UI surface
///      a friendly error.
class QuizRepository {
  final ApiClient _apiClient;
  final AiService? _aiService;
  final FirestoreService _firestoreService;

  QuizRepository({
    ApiClient? apiClient,
    AiService? aiService,
    FirestoreService? firestoreService,
  }) : _apiClient = apiClient ?? ApiClient(),
       _aiService = aiService,
       _firestoreService = firestoreService ?? FirestoreService();

  /// Resolves a display name (e.g. `"Science & Nature"`) to the canonical
  /// [QuizCategory] so the OpenTriviaDB fallback can pass the right
  /// `category=…` id. Falls back to `null` for unknown names — the
  /// [ApiClient] then calls OpenTriviaDB's unfiltered endpoint.
  int? _opentdbCategoryIdFor(String categoryName) {
    final QuizCategory? cat =
        Categories.byName(categoryName) ?? Categories.bySlug(categoryName);
    return cat?.opentdbCategoryId;
  }

  /// Primary entry point — tries AI first, falls back to OpenTriviaDB.
  Future<List<Question>> fetchQuestions({
    int amount = 10,
    String difficulty = 'medium',
    String categoryName = 'General Knowledge',
  }) async {
    final opentdbId = _opentdbCategoryIdFor(categoryName);
    if (_aiService != null) {
      try {
        final aiQuestions = await _aiService.generateQuiz(
          categoryName,
          count: amount,
          difficulty: difficulty,
          fallbackGenerator: () => _apiClient.fetchQuestions(
            amount: amount,
            difficulty: difficulty,
            category: opentdbId,
          ),
        );
        if (aiQuestions != null && aiQuestions.isNotEmpty) {
          return aiQuestions;
        }
      } catch (_) {
        // Swallow — fall through to the static fallback below.
      }
    }
    return await _apiClient.fetchQuestions(
      amount: amount,
      difficulty: difficulty,
      category: opentdbId,
    );
  }

  /// Submit a finished quiz atomically. Idempotent — calling twice with the
  /// same `result.quizRunId` is safe and will only write the underlying docs
  /// once.
  ///
  /// Returns `true` if the write actually happened, `false` if it was a
  /// duplicate (e.g. user tapped Play Again).
  Future<bool> submitResult({
    required QuizResult result,
    required User currentUser,
  }) {
    return _firestoreService.saveQuizResultTransactional(
      result: result,
      currentUser: currentUser,
    );
  }

  /// Convenience accessor so [QuizProvider] can fetch the user's rank without
  /// having to depend on another repository. Wraps `FirestoreService`.
  FirestoreService get firestoreService => _firestoreService;
}
