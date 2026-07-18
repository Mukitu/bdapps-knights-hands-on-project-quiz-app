import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../models/user.dart';

/// Badge model definition.
class BadgeItem {
  final String id;
  final String label;
  final IconData icon;
  final Color color;
  final Color glowColor;
  final String description;
  final bool Function(User user) isUnlocked;

  const BadgeItem({
    required this.id,
    required this.label,
    required this.icon,
    required this.color,
    required this.glowColor,
    required this.description,
    required this.isUnlocked,
  });
}

/// Static registry of all available badges.
class AppBadges {
  AppBadges._();

  static final List<BadgeItem> all = [
    BadgeItem(
      id: 'quiz_master',
      label: 'Quiz Master',
      icon: Icons.emoji_events_rounded,
      color: const Color(0xFFF59E0B),
      glowColor: const Color(0xFFFFD27A),
      description: 'Complete 50 quizzes',
      isUnlocked: (u) => u.totalQuizCompleted >= 50,
    ),
    BadgeItem(
      id: 'streak_7',
      label: '7 Days Streak',
      icon: Icons.local_fire_department_rounded,
      color: const Color(0xFFEF4444),
      glowColor: const Color(0xFFFFA39E),
      description: 'Maintain a 7-day streak',
      isUnlocked: (u) => u.longestStreak >= 7 || u.currentStreak >= 7,
    ),
    BadgeItem(
      id: 'speed_master',
      label: 'Speed Master',
      icon: Icons.bolt_rounded,
      color: const Color(0xFFFBBF24),
      glowColor: const Color(0xFFFDE68A),
      description: 'Average speed under 8s/question',
      isUnlocked: (u) => u.quizSpeed > 0 && u.quizSpeed <= 8.0,
    ),
    BadgeItem(
      id: 'accuracy_king',
      label: 'Accuracy King',
      icon: Icons.gps_fixed_rounded,
      color: const Color(0xFF10B981),
      glowColor: const Color(0xFF6EE7B7),
      description: 'Reach 90%+ accuracy',
      isUnlocked: (u) => u.accuracy >= 0.9,
    ),
    BadgeItem(
      id: 'premium_member',
      label: 'Premium Member',
      icon: Icons.diamond_rounded,
      color: const Color(0xFF6366F1),
      glowColor: const Color(0xFFA5B4FC),
      description: 'Upgrade to Premium',
      isUnlocked: (u) => u.isPremium,
    ),
    BadgeItem(
      id: 'top_performer',
      label: 'Top Performer',
      icon: Icons.star_rounded,
      color: const Color(0xFF2563EB),
      glowColor: const Color(0xFF60A5FA),
      description: 'Reach level 10',
      isUnlocked: (u) => u.level >= 10,
    ),
  ];
}

/// Premium Badge tile with unlock / locked states.
class AchievementBadge extends StatelessWidget {
  const AchievementBadge({
    super.key,
    required this.badge,
    required this.unlocked,
    this.index = 0,
  });

  final BadgeItem badge;
  final bool unlocked;
  final int index;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      decoration: BoxDecoration(
        gradient: unlocked
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  badge.color.withValues(alpha: 0.18),
                  badge.glowColor.withValues(alpha: 0.10),
                ],
              )
            : null,
        color: unlocked
            ? null
            : (isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : Colors.grey.withValues(alpha: 0.06)),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: unlocked
              ? badge.color.withValues(alpha: 0.55)
              : theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          width: 1.4,
        ),
        boxShadow: unlocked
            ? [
                BoxShadow(
                  color: badge.color.withValues(alpha: 0.30),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              if (unlocked)
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        badge.color.withValues(alpha: 0.55),
                        badge.color.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: unlocked
                      ? LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [badge.color, badge.glowColor],
                        )
                      : null,
                  color: unlocked
                      ? null
                      : theme.colorScheme.surfaceContainerHighest.withValues(
                          alpha: 0.6,
                        ),
                  boxShadow: unlocked
                      ? [
                          BoxShadow(
                            color: badge.color.withValues(alpha: 0.45),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                child: Icon(
                  unlocked ? badge.icon : Icons.lock_rounded,
                  color: unlocked ? Colors.white : theme.colorScheme.outline,
                  size: 20,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            badge.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              fontSize: 11,
              color: unlocked
                  ? theme.colorScheme.onSurface
                  : theme.colorScheme.onSurface.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            unlocked ? 'Unlocked' : 'Locked',
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
              color: unlocked ? badge.color : theme.colorScheme.outline,
            ),
          ),
        ],
      ),
    );

    return Tooltip(
      message: badge.description,
      child: card
          .animate(delay: (60 * index).ms)
          .fadeIn(duration: 400.ms)
          .scale(
            begin: const Offset(0.85, 0.85),
            end: const Offset(1, 1),
            curve: Curves.easeOutBack,
            duration: 500.ms,
          ),
    );
  }
}

/// Badge grid for the Identity Card.
class BadgeGrid extends StatelessWidget {
  const BadgeGrid({super.key, required this.user});
  final User user;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 0.95,
      ),
      itemCount: AppBadges.all.length,
      itemBuilder: (context, index) {
        final badge = AppBadges.all[index];
        final unlocked = badge.isUnlocked(user);
        return AchievementBadge(badge: badge, unlocked: unlocked, index: index);
      },
    );
  }
}
