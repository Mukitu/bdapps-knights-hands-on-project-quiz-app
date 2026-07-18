import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hive/hive.dart';

part 'scoreboard_entry.g.dart';

@HiveType(typeId: 0)
class ScoreboardEntry extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String categoryName;

  @HiveField(2)
  final int correctCount;

  @HiveField(3)
  final int totalQuestions;

  @HiveField(4)
  final DateTime timestamp;

  @HiveField(5)
  final String? userId;

  @HiveField(6)
  final String? displayName;

  // New optional fields added to support richer result/leaderboard data.
  // These are safe to add because Hive ignores missing fields on read.
  @HiveField(7)
  final String? difficulty;

  @HiveField(8)
  final int? xpEarned;

  @HiveField(9)
  final int? score;

  @HiveField(10)
  final double? accuracy;

  @HiveField(11)
  final int? rank;

  @HiveField(12)
  final String? quizRunId;

  ScoreboardEntry({
    required this.id,
    required this.categoryName,
    required this.correctCount,
    required this.totalQuestions,
    required this.timestamp,
    this.userId,
    this.displayName,
    this.difficulty,
    this.xpEarned,
    this.score,
    this.accuracy,
    this.rank,
    this.quizRunId,
  });

  double get accuracyValue =>
      accuracy ?? (totalQuestions == 0 ? 0.0 : correctCount / totalQuestions);

  Map<String, dynamic> toFirestore() {
    return {
      'id': id,
      'categoryName': categoryName,
      'correctCount': correctCount,
      'totalQuestions': totalQuestions,
      'timestamp': timestamp,
      'userId': userId,
      'displayName': displayName,
      'difficulty': difficulty,
      'xpEarned': xpEarned,
      'score': score,
      'accuracy': accuracyValue,
      'rank': rank,
      'quizRunId': quizRunId,
    };
  }

  factory ScoreboardEntry.fromFirestore(Map<String, dynamic> data) {
    final correct = data['correctCount'] ?? 0;
    final total = data['totalQuestions'] ?? 0;
    return ScoreboardEntry(
      id: data['id'] as String? ?? '',
      categoryName: data['categoryName'] as String? ?? '',
      correctCount: correct,
      totalQuestions: total,
      timestamp: (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
      userId: data['userId'] as String? ?? '',
      displayName: data['displayName'] as String? ?? 'Unknown',
      difficulty: data['difficulty'] as String?,
      xpEarned: data['xpEarned'] as int?,
      score: data['score'] as int?,
      accuracy:
          (data['accuracy'] as num?)?.toDouble() ??
          (total == 0 ? 0.0 : correct / total),
      rank: data['rank'] as int?,
      quizRunId: data['quizRunId'] as String?,
    );
  }
}
