import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:quiz_app/models/quiz_result.dart';
import 'package:quiz_app/models/scoreboard_entry.dart';
import 'package:quiz_app/models/user.dart';
import 'package:quiz_app/repository/scoreboard_repository.dart';
import 'package:quiz_app/repository/profile_repository.dart';
import 'package:quiz_app/repository/quiz_repository.dart';
import 'package:quiz_app/utils/device_identity.dart';
import 'package:quiz_app/utils/logger.dart';

class ScoreboardProvider extends ChangeNotifier {
  final ScoreboardRepository _repository;
  final ProfileRepository _profileRepository;
  final QuizRepository _quizRepository;

  final List<ScoreboardEntry> _history = [];
  bool _isLoadingHistory = false;
  bool _hasMoreGlobalScores = true;
  DocumentSnapshot? _lastDoc;
  String _selectedScoreboardFilter = 'all';

  StreamSubscription<QuerySnapshot>? _leaderboardSubscription;
  StreamSubscription<User?>? _userProfileSubscription;

  /// 1-based rank of the current user in the global leaderboard. Null while
  /// we don't know (e.g. user not yet on the board, or signed out).
  int? _myRank;
  User? _userProfile;

  /// PRD-2026-07-18 — phone-number is the canonical leaderboard user
  /// id. When non-empty, all rank / leaderboard reads and writes
  /// prefer this. When empty, we fall back to the device id (legacy).
  String _phoneUserId = '';
  String get phoneUserId => _phoneUserId;
  set phoneUserId(String value) {
    final trimmed = value.trim();
    if (trimmed == _phoneUserId) return;
    _phoneUserId = trimmed;
    notifyListeners();
  }

  ScoreboardProvider({
    ScoreboardRepository? repository,
    ProfileRepository? profileRepository,
    QuizRepository? quizRepository,
  }) : _repository = repository ?? ScoreboardRepository(),
       _profileRepository = profileRepository ?? ProfileRepository(),
       _quizRepository = quizRepository ?? QuizRepository();

  List<ScoreboardEntry> get history => _history;
  bool get isLoading => _isLoadingHistory;
  bool get hasMoreGlobalScores => _hasMoreGlobalScores;
  String get selectedScoreboardFilter => _selectedScoreboardFilter;
  int? get myRank => _myRank;
  User? get userProfile => _userProfile;

  /// Resolve the doc id used to key the user's leaderboard entries.
  /// Falls back to the device id for callers who haven't propagated
  /// the phone yet.
  Future<String> _resolveUserId() async {
    if (_phoneUserId.isNotEmpty) return _phoneUserId;
    return DeviceIdentity.getOrCreate();
  }

  set selectedScoreboardFilter(String filter) {
    _selectedScoreboardFilter = filter;
    notifyListeners();
    loadHistory(refresh: true);
    watchLeaderboard();
  }

  Future<void> loadHistory({bool refresh = false}) async {
    try {
      await fetchNextGlobalPage(refresh: refresh);
    } catch (e, st) {
      AppLogger.error(
        'ScoreboardProvider.loadHistory failed',
        error: e,
        stackTrace: st,
      );
    } finally {
      _isLoadingHistory = false;
      notifyListeners();
    }
  }

  Future<void> addEntry(ScoreboardEntry entry) async {
    try {
      await _repository.addEntry(entry);
      await loadHistory();
    } catch (e, st) {
      AppLogger.error(
        'ScoreboardProvider.addEntry failed',
        error: e,
        stackTrace: st,
      );
    }
  }

  /// Persists the result via the QuizRepository's idempotent transaction.
  /// After save, refreshes leaderboard + rank. Returns `true` if the write
  /// actually happened, `false` if it was a duplicate.
  ///
  /// PRD-2026-07-18: when a phone number is bound, the user is keyed by
  /// the phone; otherwise we fall back to the device id.
  Future<bool> saveQuizResult(QuizResult result) async {
    try {
      final primaryKey = await _resolveUserId();
      final user =
          _userProfile ??
          User(
            uid: primaryKey,
            email: '',
            displayName: 'Quiz Champion',
            phoneNumber: _phoneUserId.isEmpty ? null : _phoneUserId,
            subscriptionStatus: _phoneUserId.isEmpty ? null : 'REGISTERED',
            isPremium: _phoneUserId.isNotEmpty,
          );
      final wrote = await _quizRepository.submitResult(
        result: result,
        currentUser: user,
      );
      // Always refresh the view from server (it'll be the same if it was
      // a duplicate).
      await refreshRank();
      await loadHistory(refresh: true);
      return wrote;
    } catch (e, st) {
      AppLogger.error(
        'ScoreboardProvider.saveQuizResult failed',
        error: e,
        stackTrace: st,
      );
      return false;
    }
  }

  /// Begin a real-time listener on the `leaderboard` collection so any
  /// server-side update (including those from other devices) shows up here
  /// without a manual refresh.
  void watchLeaderboard() {
    _leaderboardSubscription?.cancel();
    _leaderboardSubscription = _repository
        .watchGlobalScoreboard(filter: _selectedScoreboardFilter, limit: 100)
        .listen(
          (snap) {
            _history
              ..clear()
              ..addAll(
                snap.docs.map((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  data['id'] = doc.id;
                  return ScoreboardEntry.fromFirestore(data);
                }),
              );
            _hasMoreGlobalScores = false; // we get full live list
            notifyListeners();
            refreshRank();
          },
          onError: (e, st) {
            AppLogger.error(
              'ScoreboardProvider.watchLeaderboard stream error',
              error: e,
              stackTrace: st,
            );
          },
        );
  }

  void stopWatchingLeaderboard() {
    _leaderboardSubscription?.cancel();
    _leaderboardSubscription = null;
  }

  /// Re-fetches the current user's rank. Cheap — only runs a count of users
  /// with strictly-higher XP.
  Future<void> refreshRank() async {
    final uid = await _resolveUserId();
    try {
      _myRank = await _repository.getRankForUser(uid);
      notifyListeners();
    } catch (e, st) {
      AppLogger.error(
        'ScoreboardProvider.refreshRank failed',
        error: e,
        stackTrace: st,
      );
    }
  }

  /// Hook the profile stream so the UI shows live profile updates too.
  /// Safe to call repeatedly — the previous subscription is cancelled and
  /// replaced to avoid leaks.
  Future<void> watchUserProfile() async {
    final uid = await _resolveUserId();
    _userProfileSubscription?.cancel();
    _userProfileSubscription = _profileRepository
        .watchUserProfile(uid)
        .listen(
          (user) {
            _userProfile = user;
            notifyListeners();
          },
          onError: (e, st) {
            AppLogger.error(
              'ScoreboardProvider.watchUserProfile stream error',
              error: e,
              stackTrace: st,
            );
          },
        );
  }

  /// Cancels both the leaderboard and user-profile subscriptions. Call on
  /// logout so we don't keep Firestore streams alive for a signed-out user.
  void stopWatchingAll() {
    _leaderboardSubscription?.cancel();
    _leaderboardSubscription = null;
    _userProfileSubscription?.cancel();
    _userProfileSubscription = null;
  }

  Future<void> fetchNextGlobalPage({bool refresh = false}) async {
    if (_isLoadingHistory) return;
    if (!refresh && !_hasMoreGlobalScores) return;

    if (refresh) {
      _history.clear();
      _lastDoc = null;
      _hasMoreGlobalScores = true;
    }

    _isLoadingHistory = true;
    Future.microtask(() => notifyListeners());

    try {
      final result = await _repository.getGlobalScoreboard(
        _lastDoc,
        10,
        _selectedScoreboardFilter,
      );

      if (result.entries.isNotEmpty) {
        _lastDoc = result.lastDoc;
        _history.addAll(result.entries);
      }

      if (result.entries.length < 10) {
        _hasMoreGlobalScores = false;
      }
    } catch (e, st) {
      AppLogger.error(
        'ScoreboardProvider.fetchNextGlobalPage failed',
        error: e,
        stackTrace: st,
      );
    } finally {
      _isLoadingHistory = false;
      notifyListeners();
    }
  }

  Future<void> deleteResult(String resultId) async {
    try {
      await _repository.deleteResult(resultId);
      await loadHistory(); // Refresh local history after deletion
    } catch (e, st) {
      AppLogger.error(
        'ScoreboardProvider.deleteResult failed',
        error: e,
        stackTrace: st,
      );
    }
  }

  Future<void> onRefreshGlobalScores() async {
    await fetchNextGlobalPage(refresh: true);
    await refreshRank();
  }

  @override
  void dispose() {
    _leaderboardSubscription?.cancel();
    _userProfileSubscription?.cancel();
    super.dispose();
  }
}
