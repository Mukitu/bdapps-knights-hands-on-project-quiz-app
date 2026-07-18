import 'package:quiz_app/models/user.dart';
import 'package:quiz_app/models/scoreboard_entry.dart';
import 'package:quiz_app/services/firestore_service.dart';

/// Profile / personal-results repository.
///
/// The PRD-2026-07-18 production release moves identity to a
/// device-based profile keyed by phone number (`users/{phone}`). The
/// profile repository fans phone-keyed writes/reads out to the same
/// Firestore helpers; an explicit `getProfileForPhone` keeps the
/// happy-path simple for callers that already know the phone.
class ProfileRepository {
  final FirestoreService _firestoreService;

  ProfileRepository({FirestoreService? firestoreService})
    : _firestoreService = firestoreService ?? FirestoreService();

  Future<User?> getUserProfile(String userId) async {
    return await _firestoreService.getUserProfile(userId);
  }

  Future<void> updateUserProfile(User profile) async {
    return await _firestoreService.updateUserProfile(profile);
  }

  /// Device-based profile lookup: tries `users/{phone}` first, then
  /// falls back to the legacy device-keyed doc. Returns `null` if
  /// neither exists yet.
  Future<User?> getProfileForPhone(String phone, String fallbackId) async {
    return _firestoreService.getUserProfilePreferringPhone(phone, fallbackId);
  }

  Future<List<ScoreboardEntry>> getPersonalResults(
    String userId,
    String filter,
  ) async {
    return await _firestoreService.getUserScoreboard(userId, filter: filter);
  }

  /// Live-update stream: emits the current user (or null) every time
  /// the `users/{uid}` document changes server-side.
  Stream<User?> watchUserProfile(String userId) {
    return _firestoreService.watchUserProfile(userId);
  }

  /// Streams the `users/{phone}` doc, falling back to the device-id
  /// doc when the phone-keyed one is absent. This is what the Profile
  /// page subscribes to in the new flow.
  Stream<User?> watchProfileForPhone(String phone, String fallbackId) {
    // Prefer the phone-keyed stream; the helper on the service side
    // falls back to the device id when needed.
    return _firestoreService.watchUserProfile(
      phone.trim().isEmpty ? fallbackId : phone.trim(),
    );
  }

  Future<int?> getRankForUser(String userId) {
    return _firestoreService.getRankForUser(userId);
  }
}
