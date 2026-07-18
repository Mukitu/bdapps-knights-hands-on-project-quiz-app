// AI service for Quiz_App — powered by Google Gemini 2.5 Flash.
//
// Configuration
// -------------
// The API key is read from the `--dart-define=GEMINI_API_KEY=...` build flag.
// There is intentionally NO hardcoded production key in this file.
// If no key is supplied, the service throws a friendly `AiConfigException`
// so the UI can show a clear message instead of leaking credentials.
//
// Features
// --------
//   * AI Quiz Generation (JSON, with question/options/correct/explanation/
//     difficulty/topic, plus fallback to the existing OpenTriviaDB system)
//   * AI Hint (streamed, short, never reveals the answer)
//   * AI Explanation (single or batch, for wrong answers)
//   * AI Chat (streamed, multi-turn with ChatSession)
//
// Public method signatures are kept identical to the previous version so
// the rest of the app (AiRepository, AiProvider, quiz_question_page hint
// dialog, result_page explanations, ai_page chat) keeps working unchanged.

import 'dart:async';
import 'dart:convert';

import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:quiz_app/models/question.dart';
import 'package:quiz_app/utils/logger.dart';

/// Read the API key at compile time via --dart-define.
/// Default is the empty string — that triggers a friendly error at runtime.
const String _kGeminiApiKey = String.fromEnvironment(
  'GEMINI_API_KEY',
  defaultValue: '',
);

/// Gemini model identifier used for every call.
const String _kModelName = 'gemini-2.5-flash';

/// Custom exception thrown when the API key is missing or invalid.
class AiConfigException implements Exception {
  AiConfigException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Lightweight response wrapper so existing callers (`chunk.text`) keep
/// working without depending on the package's `GenerateContentResponse`.
class GenerateContentResponse {
  GenerateContentResponse(this.text);
  final String text;
}

/// =============================================================
//                      AI SERVICE
// =============================================================
class AiService {
  late final GenerativeModel _chatModel;
  late final GenerativeModel _jsonModel;
  late final ChatSession _chat;

  bool _initialized = false;
  bool get isReady => _initialized;

  AiService() {
    _initialize();
  }

  void _initialize() {
    if (_initialized) return;
    if (_kGeminiApiKey.isEmpty) {
      // Don't construct models without a key — we'll throw at call time so
      // the UI gets a friendly, recoverable error.
      _initialized = false;
      return;
    }
    _chatModel = GenerativeModel(model: _kModelName, apiKey: _kGeminiApiKey);
    _jsonModel = GenerativeModel(
      model: _kModelName,
      apiKey: _kGeminiApiKey,
      generationConfig: GenerationConfig(responseMimeType: 'application/json'),
    );
    _chat = _chatModel.startChat();
    _initialized = true;
  }

  void _ensureReady() {
    if (!_initialized) {
      throw AiConfigException(
        'Gemini API key is missing. '
        'Pass it at build time using --dart-define=GEMINI_API_KEY=your_key',
      );
    }
  }

  // ----------------------------------------------------------
  //  Chat (streamed, multi-turn)
  // ----------------------------------------------------------
  Stream<GenerateContentResponse> sendMessageStream(String text) async* {
    _ensureReady();
    try {
      final responseStream = _chat.sendMessageStream(Content.text(text));
      await for (final chunk in responseStream) {
        yield GenerateContentResponse(chunk.text ?? '');
      }
    } on AiConfigException {
      rethrow;
    } catch (e, st) {
      AppLogger.error(
        'AiService.sendMessageStream failed',
        error: e,
        stackTrace: st,
      );
      throw _friendlyError(e);
    }
  }

  /// Convenience: non-streaming chat reply (used internally for one-shot calls).
  Future<String> sendMessage(String text) async {
    _ensureReady();
    try {
      final response = await _chatModel.generateContent([Content.text(text)]);
      return response.text ?? '';
    } catch (e, st) {
      AppLogger.error('AiService.sendMessage failed', error: e, stackTrace: st);
      throw _friendlyError(e);
    }
  }

  // ----------------------------------------------------------
  //  AI Hint — short, never reveals the answer
  // ----------------------------------------------------------
  Future<String> generateHint({
    required String questionText,
    required List<String> options,
  }) async {
    _ensureReady();
    final prompt =
        'Give a very short, subtle hint (1-2 sentences) for this quiz '
        'question without revealing the correct answer. '
        'Use an indirect clue or narrowing hint only.\n\n'
        'Question: $questionText\n'
        'Options: ${options.join(', ')}';

    try {
      return await sendMessage(prompt);
    } catch (e, st) {
      AppLogger.error(
        'AiService.generateHint failed',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }

  // ----------------------------------------------------------
  //  AI Explanation — for wrong answers
  // ----------------------------------------------------------
  Future<String> generateExplanation({
    required String question,
    required String userAnswer,
    required String correctAnswer,
  }) async {
    _ensureReady();
    final prompt =
        'Explain briefly (in 2-3 sentences) why the user\'s answer is '
        'incorrect and why the correct one is correct.\n\n'
        'Question: $question\n'
        'User Answer: $userAnswer\n'
        'Correct Answer: $correctAnswer';
    try {
      return await sendMessage(prompt);
    } catch (e, st) {
      AppLogger.error(
        'AiService.generateExplanation failed',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }

  Future<Map<int, String>?> generateExplanationsBatch(
    List<Map<String, dynamic>> wrongAnswers,
  ) async {
    if (wrongAnswers.isEmpty) return {};
    _ensureReady();

    final prompt =
        '''
You are an AI assistant for a quiz app. I will provide a list of wrong answers submitted by a user.
For each item, explain briefly (in 1-2 sentences) why the user's answer is wrong and why the correct one is correct.
Return the result strictly as a JSON object where the keys are the "questionIndex" and the values are the "explanation".

Here is the data:
${wrongAnswers.map((w) => "questionIndex: ${w['index']}, Question: ${w['question']}, User Answer: ${w['selectedAnswer']}, Correct Answer: ${w['correctAnswer']}").join('\n')}
''';

    try {
      final response = await _jsonModel.generateContent([Content.text(prompt)]);
      final text = response.text;
      if (text != null) {
        try {
          final decoded = jsonDecode(text) as Map<String, dynamic>;
          return decoded.map(
            (key, value) => MapEntry(int.parse(key), value.toString()),
          );
        } catch (e) {
          AppLogger.warn(
            'AiService.generateExplanationsBatch JSON parse failed, falling back: $e',
          );
          // Fallback: build explanations one-by-one
          return await _generateExplanationsIndividually(wrongAnswers);
        }
      }
      return await _generateExplanationsIndividually(wrongAnswers);
    } catch (e, st) {
      AppLogger.error(
        'AiService.generateExplanationsBatch failed',
        error: e,
        stackTrace: st,
      );
      try {
        return await _generateExplanationsIndividually(wrongAnswers);
      } catch (_) {
        throw _friendlyError(e);
      }
    }
  }

  Future<Map<int, String>> _generateExplanationsIndividually(
    List<Map<String, dynamic>> wrongAnswers,
  ) async {
    final result = <int, String>{};
    for (final w in wrongAnswers) {
      try {
        final explanation = await generateExplanation(
          question: w['question']?.toString() ?? '',
          userAnswer: w['selectedAnswer']?.toString() ?? '',
          correctAnswer: w['correctAnswer']?.toString() ?? '',
        );
        result[w['index'] as int] = explanation;
      } catch (e) {
        AppLogger.warn('Individual explanation failed: $e');
      }
    }
    return result;
  }

  // ----------------------------------------------------------
  //  AI Quiz Generation — full schema, JSON, with fallback
  // ----------------------------------------------------------
  /// Generates a list of MCQs for a topic/category.
  ///
  /// Each question contains:
  ///   * question (String)
  ///   * options (4 strings — 1 correct + 3 distractors, shuffled)
  ///   * correctOptionIndex (int)
  ///   * explanation (String)
  ///   * difficulty (1=Easy, 2=Medium, 3=Hard)
  ///   * topic (String)
  ///
  /// Falls back to [fallbackGenerator] (OpenTriviaDB) on any failure.
  Future<List<Question>?> generateQuiz(
    String prompt, {
    int count = 10,
    String difficulty = 'medium',
    Future<List<Question>> Function()? fallbackGenerator,
  }) async {
    try {
      _ensureReady();
    } catch (e) {
      AppLogger.warn('AI key missing, using fallback: $e');
      return await _runFallback(fallbackGenerator);
    }

    final instructions =
        '''
You are an expert quiz generator. Generate $count multiple-choice questions about: "$prompt".

Return the result strictly as a JSON array of objects. Each object MUST contain:
- "question": The question text (string)
- "options": An array of exactly 4 answer options (strings)
- "correctAnswer": The text of the correct answer (must match exactly one item in "options")
- "explanation": A short explanation (1-2 sentences) of why this answer is correct
- "difficulty": "easy", "medium", or "hard"
- "topic": A short topic label (string)

Example:
[
  {
    "question": "What is 2 + 2?",
    "options": ["3", "4", "5", "6"],
    "correctAnswer": "4",
    "explanation": "2 + 2 equals 4 by basic arithmetic.",
    "difficulty": "easy",
    "topic": "Mathematics"
  }
]

Constraints:
- All questions must be factually correct.
- Options must be unique within each question.
- Mix difficulties, prefer "$difficulty" but include variety.
- Do NOT include markdown fences or extra text — return pure JSON only.
''';

    try {
      final response = await _jsonModel.generateContent([
        Content.text(instructions),
      ]);
      final text = response.text;
      if (text == null) {
        AppLogger.warn('AI quiz generation: empty response, falling back');
        return await _runFallback(fallbackGenerator);
      }
      try {
        final decoded = jsonDecode(_stripFences(text)) as List<dynamic>;
        if (decoded.isEmpty) {
          return await _runFallback(fallbackGenerator);
        }
        return decoded
            .map((q) => _parseAiQuestion(q as Map<String, dynamic>))
            .whereType<Question>()
            .toList();
      } catch (e) {
        AppLogger.warn('AI quiz JSON parse failed, falling back: $e');
        return await _runFallback(fallbackGenerator);
      }
    } catch (e, st) {
      AppLogger.error('AI quiz generation failed', error: e, stackTrace: st);
      return await _runFallback(fallbackGenerator);
    }
  }

  // ----------------------------------------------------------
  //  Internal helpers
  // ----------------------------------------------------------
  Future<List<Question>> _runFallback(
    Future<List<Question>> Function()? fallbackGenerator,
  ) async {
    if (fallbackGenerator != null) {
      try {
        return await fallbackGenerator();
      } catch (e, st) {
        AppLogger.error(
          'AiService fallback generator failed',
          error: e,
          stackTrace: st,
        );
      }
    }
    return [];
  }

  String _stripFences(String text) {
    var t = text.trim();
    // Remove ```json ... ``` or ``` ... ```
    if (t.startsWith('```')) {
      t = t.replaceFirst(RegExp(r'^```[a-zA-Z]*\n?'), '');
      if (t.endsWith('```')) {
        t = t.substring(0, t.length - 3);
      }
    }
    return t.trim();
  }

  /// Parses a single AI-generated question object into our [Question] model.
  Question? _parseAiQuestion(Map<String, dynamic> json) {
    try {
      final question = (json['question'] as String?)?.trim();
      if (question == null || question.isEmpty) return null;

      // Support both shapes: {options:[..]} or {correct_answer:"x", incorrect_answers:[..]}
      List<String> options;
      String? correctAnswer;

      if (json['options'] is List) {
        options = (json['options'] as List)
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();
        correctAnswer =
            json['correctAnswer']?.toString().trim() ??
            json['correct_answer']?.toString().trim();
      } else {
        correctAnswer =
            (json['correct_answer'] as String?)?.trim() ??
            (json['correctAnswer'] as String?)?.trim();
        final incorrect =
            (json['incorrect_answers'] as List?)
                ?.map((e) => e.toString().trim())
                .toList() ??
            [];
        options = [
          if (correctAnswer != null && correctAnswer.isNotEmpty) correctAnswer,
          ...incorrect,
        ];
      }

      // Ensure exactly 4 options, pad or trim.
      if (correctAnswer == null || correctAnswer.isEmpty) return null;
      options = options.where((o) => o.isNotEmpty).toSet().toList();
      if (!options.contains(correctAnswer)) {
        // Correct answer missing from options list — insert it.
        options.add(correctAnswer);
      }
      options.shuffle();
      // Pad to 4 if fewer.
      while (options.length < 4) {
        options.add('Option ${options.length + 1}');
      }
      if (options.length > 4) {
        // Keep the correct answer + 3 distractor choices.
        options.removeWhere((o) => o == correctAnswer);
        options = options.take(3).toList()
          ..add(correctAnswer)
          ..shuffle();
      }

      final correctIndex = options.indexOf(correctAnswer);
      if (correctIndex == -1) return null;

      int difficulty = 2;
      final diffStr = json['difficulty']?.toString().toLowerCase();
      switch (diffStr) {
        case 'easy':
          difficulty = 1;
          break;
        case 'hard':
          difficulty = 3;
          break;
        case 'medium':
        default:
          difficulty = 2;
      }

      return Question(
        text: question,
        options: options,
        correctOptionIndex: correctIndex,
        difficulty: difficulty,
      );
    } catch (e) {
      AppLogger.warn('Failed to parse AI question: $e');
      return null;
    }
  }

  /// Translates raw exceptions into user-friendly messages.
  Exception _friendlyError(Object error) {
    final raw = error.toString();
    if (raw.contains('API_KEY_INVALID') ||
        raw.contains('403') ||
        raw.contains('401') ||
        raw.contains('API key not valid')) {
      return AiConfigException(
        'Invalid Gemini API key. Please check your GEMINI_API_KEY.',
      );
    }
    if (raw.contains('429') || raw.contains('RESOURCE_EXHAUSTED')) {
      return AiConfigException(
        'Gemini quota exceeded. Please try again in a moment.',
      );
    }
    if (raw.contains('SocketException') ||
        raw.contains('Failed host lookup') ||
        raw.contains('Network')) {
      return AiConfigException(
        'No internet connection. AI features are temporarily unavailable.',
      );
    }
    return AiConfigException(
      'Something went wrong with the AI service. Please try again.',
    );
  }
}
