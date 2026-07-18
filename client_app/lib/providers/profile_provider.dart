import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:quiz_app/models/user.dart';
import 'package:quiz_app/repository/profile_repository.dart';
import 'package:quiz_app/models/scoreboard_entry.dart';
import 'package:quiz_app/utils/device_identity.dart';
import 'package:quiz_app/utils/logger.dart';

/// User-profile / personal-results provider.
///
/// PRD-2026-07-18 — Device Based Profile:
///
///   * Identity = phone number (i.e. `users/{phone}` is the Firestore
///     document). The phone is the user-facing UID and the source of
///     truth on the server.
///   * Falls back to the device-id keyed profile when a user opens the
///     app for the first time and has not yet bound a phone (so the
///     avatar / stats they accumulated on the previous build aren't
///     lost). Once the provider sees a phone, it switches to the
///     phone-keyed stream.
class ProfileProvider extends ChangeNotifier {
  final ProfileRepository _profileRepository;

  User? _userProfile;
  bool _isLoading = false;
  StreamSubscription<User?>? _profileSubscription;
  String? _watchedPhone;

  String _selectedProfileFilter = 'Monthly';
  final List<ScoreboardEntry> _personalHistory = [];
  bool _isLoadingPersonalHistory = false;

  ProfileProvider({ProfileRepository? profileRepository})
    : _profileRepository = profileRepository ?? ProfileRepository();

  User? get userProfile => _userProfile;
  bool get isLoading => _isLoading;
  String get selectedProfileFilter => _selectedProfileFilter;
  List<ScoreboardEntry> get personalHistory => _personalHistory;
  bool get isLoadingPersonalHistory => _isLoadingPersonalHistory;
  int? get globalRank => _globalRank;

  int? _globalRank;
  set globalRank(int? rank) {
    if (_globalRank == rank) return;
    _globalRank = rank;
    notifyListeners();
  }

  set selectedProfileFilter(String filter) {
    _selectedProfileFilter = filter;
    notifyListeners();
    loadPersonalResults();
  }

  /// Begin watching the current user's profile in real-time. Safe to
  /// call repeatedly — the underlying subscription is cancelled and
  /// replaced.
  ///
  /// Pass [phone] when the subscription provider has resolved a
  /// phone number — the stream then keys off `users/{phone}`. When
  /// [phone] is empty the stream falls back to the device-id key for
  /// backwards compatibility with pre-rollout installs.
  Future<void> watchCurrentUserProfile({String phone = ''}) async {
    final deviceUid = await DeviceIdentity.getOrCreate();
    _watchedPhone = phone.trim().isEmpty ? null : phone.trim();
    final primaryKey = _watchedPhone ?? deviceUid;
    _profileSubscription?.cancel();
    _isLoading = true;
    notifyListeners();

    // If a phone is bound, try the phone-keyed doc first; otherwise
    // also resolve via the repo helper that handles the fallback path.
    if (_watchedPhone != null && _watchedPhone != deviceUid) {
      // Hydrate from phone-keyed doc synchronously so the first frame
      // has data even before the stream fires.
      final initial = await _profileRepository.getProfileForPhone(
        _watchedPhone!,
        deviceUid,
      );
      _userProfile = initial;
      _isLoading = false;
      notifyListeners();
    }

    _profileSubscription = _profileRepository
        .watchUserProfile(primaryKey)
        .listen(
          (user) {
            _userProfile = user;
            _isLoading = false;
            notifyListeners();
          },
          onError: (e, st) {
            AppLogger.error(
              'ProfileProvider.watchCurrentUserProfile stream error',
              error: e,
              stackTrace: st,
            );
            _isLoading = false;
            notifyListeners();
          },
        );
  }

  /// Stop watching the profile (used when navigating away or signing
  /// out).
  void stopWatchingProfile() {
    _profileSubscription?.cancel();
    _profileSubscription = null;
    _userProfile = null;
    _watchedPhone = null;
    notifyListeners();
  }

  /// One-shot loader kept for backward compatibility — now just
  /// delegates to the stream so existing callers automatically get
  /// live updates.
  Future<void> loadCurrentUserProfile() async {
    await watchCurrentUserProfile();
  }

  Future<void> loadUserProfile(String userId) async {
    _isLoading = true;
    notifyListeners();
    try {
      _userProfile = await _profileRepository.getUserProfile(userId);
    } catch (e, st) {
      AppLogger.error(
        'ProfileProvider.loadUserProfile failed',
        error: e,
        stackTrace: st,
      );
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> updateUserProfile(User updatedProfile) async {
    _isLoading = true;
    notifyListeners();
    try {
      await _profileRepository.updateUserProfile(updatedProfile);
      _userProfile = updatedProfile;
    } catch (e, st) {
      AppLogger.error(
        'ProfileProvider.updateUserProfile failed',
        error: e,
        stackTrace: st,
      );
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadPersonalResults() async {
    _isLoadingPersonalHistory = true;
    notifyListeners();
    try {
      final primaryKey = _watchedPhone ?? await DeviceIdentity.getOrCreate();
      final results = await _profileRepository.getPersonalResults(
        primaryKey,
        _selectedProfileFilter,
      );
      AppLogger.debug(
        'Loaded ${results.length} scoreboard entries for user $primaryKey '
        'with filter $_selectedProfileFilter',
      );
      _personalHistory.clear();
      _personalHistory.addAll(results);
      notifyListeners();
    } catch (e, st) {
      AppLogger.error(
        'ProfileProvider.loadPersonalResults failed',
        error: e,
        stackTrace: st,
      );
    } finally {
      _isLoadingPersonalHistory = false;
      notifyListeners();
    }
  }

  Future<int?> fetchRank() async {
    final primaryKey = _watchedPhone ?? await DeviceIdentity.getOrCreate();
    try {
      final rank = await _profileRepository.getRankForUser(primaryKey);
      _globalRank = rank;
      notifyListeners();
      return rank;
    } catch (e, st) {
      AppLogger.error(
        'ProfileProvider.fetchRank failed',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }

  @override
  void dispose() {
    _profileSubscription?.cancel();
    super.dispose();
  }
}
