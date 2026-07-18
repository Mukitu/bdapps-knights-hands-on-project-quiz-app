import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:quiz_app/models/question.dart';
import 'package:quiz_app/models/quiz_result.dart';
import 'package:quiz_app/models/user.dart';
import 'package:quiz_app/repository/quiz_repository.dart';
import 'package:quiz_app/utils/device_identity.dart';
import 'package:quiz_app/utils/idempotency.dart';

enum QuizStatus { idle, active, finished }

class QuizProvider extends ChangeNotifier {
  static const int totalSeconds = 15;

  final QuizRepository _repository;

  QuizProvider({QuizRepository? repository})
    : _repository = repository ?? QuizRepository();

  List<Question> _questions = [];
  int _currentIndex = 0;
  List<int?> _selectedAnswers = [];
  int _correctCount = 0;
  int _secondsLeft = totalSeconds;
  QuizStatus _status = QuizStatus.idle;
  Timer? _timer;
  String _categoryName = 'General Knowledge';
  String _difficulty = 'medium';
  DateTime _startTime = DateTime.now();

  /// Unique run id, generated each time a *new* quiz starts (not on
  /// Play Again). Used as the Firestore idempotency key so repeated saves
  /// are no-ops.
  String _quizRunId = IdempotencyKey.raw();

  /// Set after the result is submitted to Firestore so the result page can
  /// re-render with the user's current rank and the public URL.
  bool _submitted = false;
  bool _isSubmitting = false;
  int? _userRank;

  /// PRD-2026-07-18 — phone-number is the canonical quiz user id.
  /// When non-empty, the Firestore writes address `users/{phone}` and
  /// the `userId` field in `QuizResult` is the phone; otherwise we
  /// fall back to the device id.
  String _phoneUserId = '';
  String get phoneUserId => _phoneUserId;
  set phoneUserId(String value) {
    final trimmed = value.trim();
    if (trimmed == _phoneUserId) return;
    _phoneUserId = trimmed;
    notifyListeners();
  }

  List<Question> get questions => _questions;
  int get currentIndex => _currentIndex;
  List<int?> get selectedAnswers => _selectedAnswers;
  int get score => _correctCount;
  int get secondsLeft => _secondsLeft;
  QuizStatus get status => _status;
  String get categoryName => _categoryName;
  String get difficulty => _difficulty;
  DateTime get startTime => _startTime;
  String get quizRunId => _quizRunId;
  bool get submitted => _submitted;
  bool get isSubmitting => _isSubmitting;
  int? get userRank => _userRank;

  Question get currentQuestion => _questions.isEmpty
      ? (throw StateError('No questions loaded'))
      : _questions[_currentIndex.clamp(0, _questions.length - 1)];

  bool get isLastQuestion => _currentIndex == _questions.length - 1;

  int? get currentAnswer {
    if (_selectedAnswers.isEmpty) return null;
    if (_currentIndex < 0 || _currentIndex >= _selectedAnswers.length) {
      return null;
    }
    return _selectedAnswers[_currentIndex];
  }

  bool get hasAnswered => currentAnswer != null;

  void setCategoryName(String name) {
    _categoryName = name;
    notifyListeners();
  }

  /// Build a [QuizResult] snapshot from the current quiz state.
  QuizResult get result {
    // Iterate the two lists *by index* and bound to the shorter of the
    // two. The previous version used `_selectedAnswers.indexOf(a)`
    // inside `where(...)`: that (a) crashed with RangeError when the two
    // lists had different lengths, and (b) returned the *first* matching
    // slot when two questions had identical selected answers, producing
    // a silently wrong wrong-count.
    var wrong = 0;
    final upper = _selectedAnswers.length < _questions.length
        ? _selectedAnswers.length
        : _questions.length;
    for (var i = 0; i < upper; i++) {
      final a = _selectedAnswers[i];
      if (a == null) continue;
      if (a != _questions[i].correctOptionIndex) wrong++;
    }
    final userId = _phoneUserId.isNotEmpty
        ? _phoneUserId
        : (DeviceIdentity.currentOrNull ?? 'anonymous');
    return QuizResult.fromQuizState(
      quizRunId: _quizRunId,
      userId: userId,
      userName: 'Quiz Champion',
      categoryName: _categoryName,
      difficulty: _difficulty,
      totalQuestions: _questions.length,
      correctCount: _correctCount,
      wrongCount: wrong,
      score: _correctCount * 10 + (wrong == 0 ? 20 : 0), // simple scoring
      xpEarned: _correctCount * 10 + (wrong == 0 ? 50 : 0),
      quizTime: _startTime,
      submittedAt: DateTime.now(),
      selectedAnswers: List<int?>.from(_selectedAnswers),
      questions: List<Question>.from(_questions),
    );
  }

  Future<List<Question>> fetchQuestions({
    int amount = 10,
    String difficulty = 'medium',
  }) async {
    return await _repository.fetchQuestions(
      amount: amount,
      difficulty: difficulty,
      categoryName: _categoryName,
    );
  }

  // sample questions (hardcoded for now)
  static final List<Question> sampleQuestions = [
    Question(
      text: 'What is the capital of France?',
      options: ['Berlin', 'Madrid', 'Paris', 'Rome'],
      correctOptionIndex: 2,
      difficulty: 1,
    ),
    Question(
      text: 'Who wrote "To Kill a Mockingbird"?',
      options: [
        'Harper Lee',
        'Mark Twain',
        'Ernest Hemingway',
        'F. Scott Fitzgerald',
      ],
      correctOptionIndex: 0,
      difficulty: 2,
    ),
    Question(
      text: 'What is the largest planet in our solar system?',
      options: ['Earth', 'Jupiter', 'Mars', 'Saturn'],
      correctOptionIndex: 1,
      difficulty: 1,
    ),
    Question(
      text: 'Which element has the chemical symbol "O"?',
      options: ['Gold', 'Oxygen', 'Silver', 'Hydrogen'],
      correctOptionIndex: 1,
      difficulty: 1,
    ),
    Question(
      text: 'What year did the Berlin Wall fall?',
      options: ['1987', '1989', '1991', '1993'],
      correctOptionIndex: 1,
      difficulty: 3,
    ),
    Question(
      text: 'What is the capital of Germany?',
      options: ['Vienna', 'Zurich', 'Berlin', 'Hamburg'],
      correctOptionIndex: 2,
      difficulty: 1,
    ),
  ];

  void startQuiz(List<Question>? questions, {String difficulty = 'medium'}) {
    _questions = questions ?? sampleQuestions;
    _currentIndex = 0;
    _correctCount = 0;
    _selectedAnswers = List.filled(_questions.length, null);
    _secondsLeft = totalSeconds;
    _status = QuizStatus.active;
    _startTime = DateTime.now();
    _difficulty = difficulty;
    // Fresh run ⇒ fresh idempotency key. Play Again will *not* call this,
    // so it reuses the previous key and the second submit is a no-op.
    _quizRunId = IdempotencyKey.raw();
    _submitted = false;
    _isSubmitting = false;
    _userRank = null;
    _startTimer();
    notifyListeners();
  }

  void selectedAnswer(int answerIndex) {
    if (_status != QuizStatus.active || hasAnswered) return;

    _cancelTimer();
    _selectedAnswers[_currentIndex] = answerIndex;

    if (answerIndex == currentQuestion.correctOptionIndex) {
      _correctCount++;
    }
    notifyListeners();

    Future.delayed(const Duration(seconds: 1), _advance);
  }

  void _advance() {
    if (isLastQuestion) {
      _status = QuizStatus.finished;
      _cancelTimer();
      notifyListeners();
    } else {
      _currentIndex++;
      _startTimer();
      notifyListeners();
    }
  }

  void _startTimer() {
    _secondsLeft = totalSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), _tick);
  }

  void _tick(Timer timer) {
    if (_secondsLeft > 0) {
      _secondsLeft--;
      notifyListeners();
    } else {
      _cancelTimer();
    }
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  /// Persists the quiz result to Firestore atomically. Idempotent — calling
  /// twice (e.g. from Play Again) only writes the underlying docs once.
  Future<bool> submitResult({User? currentUser}) async {
    if (_submitted || _isSubmitting) return false;
    _isSubmitting = true;
    notifyListeners();
    try {
      final user = currentUser ?? _readUserFromAuth();
      final wrote = await _repository.submitResult(
        result: result,
        currentUser: user,
      );
      _submitted = true;
      // Fetch the user's current rank for the share card.
      try {
        _userRank = await _repository.firestoreService.getRankForUser(user.uid);
      } catch (_) {
        _userRank = null;
      }
      return wrote;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  User _readUserFromAuth() {
    final primaryKey = _phoneUserId.isNotEmpty
        ? _phoneUserId
        : (DeviceIdentity.currentOrNull ?? 'anonymous');
    return User(
      uid: primaryKey,
      email: '',
      displayName: 'Quiz Champion',
      phoneNumber: _phoneUserId.isEmpty ? null : _phoneUserId,
      subscriptionStatus: _phoneUserId.isEmpty ? null : 'REGISTERED',
      isPremium: _phoneUserId.isNotEmpty,
    );
  }

  /// Reset all state back to idle.
  void reset() {
    _cancelTimer();
    _questions = [];
    _currentIndex = 0;
    _selectedAnswers = [];
    _correctCount = 0;
    _secondsLeft = totalSeconds;
    _status = QuizStatus.idle;
    _submitted = false;
    _isSubmitting = false;
    _userRank = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _cancelTimer();
    super.dispose();
  }
}
