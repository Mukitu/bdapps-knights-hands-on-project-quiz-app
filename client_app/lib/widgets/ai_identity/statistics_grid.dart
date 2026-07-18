import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../models/user.dart';
import '../../utils/theme/app_colors.dart';

/// A single premium stat card.
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.gradient,
    this.accent,
    this.index = 0,
  });

  final IconData icon;
  final String label;
  final String value;
  final List<Color> gradient;
  final Color? accent;
  final int index;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                _firstOr(
                  gradient,
                  AppColors.emerald500,
                ).withValues(alpha: 0.14),
                _lastOr(gradient, AppColors.emerald300).withValues(alpha: 0.05),
              ],
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: (accent ?? _firstOr(gradient, AppColors.emerald500))
                  .withValues(alpha: 0.28),
              width: 1.1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: gradient.isEmpty
                        ? [AppColors.emerald500, AppColors.emerald300]
                        : gradient,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: _firstOr(
                        gradient,
                        AppColors.emerald500,
                      ).withValues(alpha: 0.35),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(icon, color: Colors.white, size: 16),
              ),
              const SizedBox(height: 10),
              Text(
                value,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  fontSize: 19,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontSize: 11,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        )
        .animate(delay: (50 * index).ms)
        .fadeIn(duration: 350.ms)
        .moveY(begin: 12, end: 0, curve: Curves.easeOutCubic);
  }
}

/// Bounds-safe accessors for a `List<Color>` that may be supplied by
/// a caller. An empty gradient previously crashed `gradient.first` /
/// `gradient.last`. These helpers default to a safe color so the UI
/// renders instead of throwing.
Color _firstOr(List<Color> colors, Color fallback) =>
    colors.isEmpty ? fallback : colors.first;
Color _lastOr(List<Color> colors, Color fallback) =>
    colors.isEmpty ? fallback : colors.last;

/// Statistics grid for the AI Identity card.
class StatisticsGrid extends StatelessWidget {
  const StatisticsGrid({super.key, required this.user});
  final User user;

  @override
  Widget build(BuildContext context) {
    final avgScore = user.totalQuizCompleted == 0
        ? 0
        : ((user.correctAnswers * 100) / (user.totalQuizCompleted * 10))
              .clamp(0, 100)
              .round();
    final todayProgress = user.accuracy > 0
        ? '${(user.accuracy * 100).round()}%'
        : '0%';

    final stats = [
      StatTileData(
        icon: Icons.quiz_rounded,
        label: 'Total Quiz',
        value: '${user.totalQuizCompleted}',
        gradient: [AppColors.emerald500, AppColors.emerald300],
        accent: AppColors.emerald500,
      ),
      StatTileData(
        icon: Icons.check_circle_rounded,
        label: 'Total Correct',
        value: '${user.correctAnswers}',
        gradient: [AppColors.blue500, AppColors.blue400],
        accent: AppColors.blue500,
      ),
      StatTileData(
        icon: Icons.cancel_rounded,
        label: 'Total Wrong',
        value: '${user.wrongAnswers}',
        gradient: [AppColors.error, const Color(0xFFFCA5A5)],
        accent: AppColors.error,
      ),
      StatTileData(
        icon: Icons.workspace_premium_rounded,
        label: 'Best Category',
        value: 'General',
        gradient: [const Color(0xFF8B5CF6), const Color(0xFFC4B5FD)],
        accent: const Color(0xFF8B5CF6),
      ),
      StatTileData(
        icon: Icons.analytics_rounded,
        label: 'Average Score',
        value: '$avgScore%',
        gradient: [const Color(0xFFF59E0B), const Color(0xFFFCD34D)],
        accent: const Color(0xFFF59E0B),
      ),
      StatTileData(
        icon: Icons.trending_up_rounded,
        label: "Today's Progress",
        value: todayProgress,
        gradient: [AppColors.emerald600, AppColors.blue500],
        accent: AppColors.emerald600,
      ),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.0,
      ),
      itemCount: stats.length,
      itemBuilder: (context, index) {
        final s = stats[index];
        return StatTile(
          icon: s.icon,
          label: s.label,
          value: s.value,
          gradient: s.gradient,
          accent: s.accent,
          index: index,
        );
      },
    );
  }
}

class StatTileData {
  final IconData icon;
  final String label;
  final String value;
  final List<Color> gradient;
  final Color accent;

  StatTileData({
    required this.icon,
    required this.label,
    required this.value,
    required this.gradient,
    required this.accent,
  });
}
