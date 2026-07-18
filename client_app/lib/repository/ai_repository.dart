import 'package:quiz_app/models/question.dart';
import 'package:quiz_app/services/ai_service.dart';

class AiRepository {
  final AiService aiService;

  AiRepository({required this.aiService});

  /// Streamed chat (multi-turn).
  Stream<GenerateContentResponse> sendMessageStream(String text) {
    return aiService.sendMessageStream(text);
  }

  /// One-shot non-streaming chat.
  Future<String> sendMessage(String text) {
    return aiService.sendMessage(text);
  }

  /// Short AI hint for a quiz question.
  Future<String> generateHint({
    required String questionText,
    required List<String> options,
  }) {
    return aiService.generateHint(questionText: questionText, options: options);
  }

  /// Single AI explanation for a wrong answer.
  Future<String> generateExplanation({
    required String question,
    required String userAnswer,
    required String correctAnswer,
  }) {
    return aiService.generateExplanation(
      question: question,
      userAnswer: userAnswer,
      correctAnswer: correctAnswer,
    );
  }

  /// Batch AI explanations — returns map of questionIndex → explanation.
  Future<Map<int, String>?> generateExplanationsBatch(
    List<Map<String, dynamic>> wrongAnswers,
  ) {
    return aiService.generateExplanationsBatch(wrongAnswers);
  }

  /// Generate a full quiz via Gemini (with fallback).
  Future<List<Question>?> generateQuiz(String prompt) {
    return aiService.generateQuiz(prompt);
  }
}
