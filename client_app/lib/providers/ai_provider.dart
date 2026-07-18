import 'package:flutter/foundation.dart';
import 'package:quiz_app/models/chat_message.dart';
import 'package:quiz_app/repository/ai_repository.dart';
import 'package:quiz_app/services/ai_service.dart';
import 'package:quiz_app/utils/logger.dart';

class AiProvider extends ChangeNotifier {
  final AiRepository aiRepository;

  AiProvider({required this.aiRepository});

  final List<ChatMessage> _messages = [];
  List<ChatMessage> get messages => _messages;

  bool _isGenerating = false;
  bool get isGenerating => _isGenerating;

  String _currentGeneratingText = '';
  String get currentGeneratingText => _currentGeneratingText;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  bool _isQuizGenerationMode = false;
  bool get isQuizGenerationMode => _isQuizGenerationMode;

  void toggleQuizGenerationMode(bool value) {
    _isQuizGenerationMode = value;
    notifyListeners();
  }

  /// Send a chat message — streamed response.
  void sendMessage(String text) {
    if (_isQuizGenerationMode) {
      _generateQuiz(text);
      return;
    }

    final trimmedText = text.trim();
    if (trimmedText.isEmpty || _isGenerating) return;

    _messages.add(ChatMessage(text: trimmedText, isUser: true));
    _isGenerating = true;
    _currentGeneratingText = '';
    _errorMessage = null;
    notifyListeners();

    try {
      final responseStream = aiRepository.sendMessageStream(trimmedText);
      responseStream.listen(
        (chunk) {
          _currentGeneratingText += chunk.text;
          notifyListeners();
        },
        onError: (error) {
          _errorMessage = _friendlyMessage(error);
          _messages.add(ChatMessage(text: _errorMessage!, isUser: false));
          _isGenerating = false;
          _currentGeneratingText = '';
          notifyListeners();
        },
        onDone: () {
          if (_errorMessage == null) {
            _messages.add(
              ChatMessage(text: _currentGeneratingText, isUser: false),
            );
          }
          _isGenerating = false;
          _currentGeneratingText = '';
          notifyListeners();
        },
      );
    } catch (e) {
      _errorMessage = _friendlyMessage(e);
      _messages.add(ChatMessage(text: _errorMessage!, isUser: false));
      _isGenerating = false;
      _currentGeneratingText = '';
      notifyListeners();
    }
  }

  Future<void> _generateQuiz(String prompt) async {
    final trimmedPrompt = prompt.trim();
    if (trimmedPrompt.isEmpty || _isGenerating) return;

    _messages.add(
      ChatMessage(text: 'Generate a quiz: $trimmedPrompt', isUser: true),
    );
    _isGenerating = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final quiz = await aiRepository.generateQuiz(trimmedPrompt);
      if (quiz != null && quiz.isNotEmpty) {
        _messages.add(
          ChatMessage(
            text: 'I have generated a quiz for you!',
            isUser: false,
            generatedQuiz: quiz,
          ),
        );
      } else {
        _errorMessage =
            'I couldn\'t generate a quiz right now. Please try again with a different topic.';
        _messages.add(ChatMessage(text: _errorMessage!, isUser: false));
      }
    } on AiConfigException catch (e) {
      _errorMessage = e.message;
      _messages.add(ChatMessage(text: _errorMessage!, isUser: false));
    } catch (e) {
      _errorMessage = _friendlyMessage(e);
      _messages.add(ChatMessage(text: _errorMessage!, isUser: false));
    } finally {
      _isGenerating = false;
      notifyListeners();
    }
  }

  bool _isGeneratingExplanations = false;
  bool get isGeneratingExplanations => _isGeneratingExplanations;

  Map<int, String> _explanations = {};
  Map<int, String> get explanations => _explanations;

  Future<void> fetchExplanationsBatch(
    List<Map<String, dynamic>> wrongAnswers,
  ) async {
    if (wrongAnswers.isEmpty) return;
    _isGeneratingExplanations = true;
    _explanations = {};
    notifyListeners();

    try {
      final result = await aiRepository.generateExplanationsBatch(wrongAnswers);
      if (result != null) {
        _explanations = result;
      }
    } on AiConfigException catch (e, st) {
      AppLogger.error('AI explanation error', error: e, stackTrace: st);
    } catch (e, st) {
      AppLogger.error('AI explanation error', error: e, stackTrace: st);
    } finally {
      _isGeneratingExplanations = false;
      notifyListeners();
    }
  }

  /// Translates raw exceptions into friendly user messages.
  String _friendlyMessage(Object error) {
    if (error is AiConfigException) return error.message;
    final raw = error.toString();
    if (raw.contains('API_KEY_INVALID') ||
        raw.contains('API key not valid') ||
        raw.contains('401') ||
        raw.contains('403')) {
      return 'Invalid Gemini API key. Please check your configuration.';
    }
    if (raw.contains('429') || raw.contains('RESOURCE_EXHAUSTED')) {
      return 'Gemini quota exceeded. Please try again shortly.';
    }
    if (raw.contains('SocketException') ||
        raw.contains('Network') ||
        raw.contains('Failed host lookup')) {
      return 'No internet connection. AI features are temporarily unavailable.';
    }
    return 'Something went wrong with the AI service. Please try again.';
  }
}
