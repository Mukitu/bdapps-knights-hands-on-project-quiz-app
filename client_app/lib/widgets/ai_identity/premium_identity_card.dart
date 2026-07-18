import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../models/user.dart';
import '../../utils/theme/app_colors.dart';
import 'animated_progress_ring.dart';

/// The Premium AI Identity Card.
///
/// Glassmorphism + Emerald/Blue gradient + animated XP ring
/// + comprehensive user stats grid + premium status badge.
class PremiumIdentityCard extends StatelessWidget {
  const PremiumIdentityCard({super.key, required this.user});
  final User user;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final welcomeMessage = _buildWelcomeMessage();

    return Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: AppColors.emerald500.withValues(alpha: 0.20),
                blurRadius: 28,
                offset: const Offset(0, 14),
              ),
              BoxShadow(
                color: AppColors.blue500.withValues(alpha: 0.15),
                blurRadius: 40,
                offset: const Offset(0, 22),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: Stack(
              children: [
                // Base emerald-blue gradient
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [AppColors.emerald600, AppColors.blue600],
                      ),
                    ),
                  ),
                ),
                // Aurora overlay
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(-0.7, -0.9),
                        radius: 1.2,
                        colors: [
                          AppColors.emerald400.withValues(alpha: 0.45),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(1.0, 1.1),
                        radius: 1.1,
                        colors: [
                          AppColors.blue400.withValues(alpha: 0.45),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
                // Soft glossy highlight on top
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 110,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white.withValues(alpha: 0.20),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
                // Glass border
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.25),
                        width: 1.2,
                      ),
                    ),
                  ),
                ),
                // Content
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHeader(theme, welcomeMessage),
                      const SizedBox(height: 18),
                      _buildProgressRow(theme),
                      const SizedBox(height: 18),
                      _buildStatsGrid(theme),
                    ],
                  ),
                ),
              ],
            ),
          ),
        )
        .animate()
        .fadeIn(duration: 450.ms, curve: Curves.easeOut)
        .moveY(begin: 16, end: 0, duration: 600.ms, curve: Curves.easeOutCubic);
  }

  String _buildWelcomeMessage() {
    final hour = DateTime.now().hour;
    if (hour < 5) return 'Burning the midnight oil';
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    if (hour < 21) return 'Good evening';
    return 'Good night';
  }

  Widget _buildHeader(ThemeData theme, String welcomeMessage) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: AppColors.emerald300,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.emerald300,
                                blurRadius: 6,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'AI IDENTITY',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.4,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (user.isPremium)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFBBF24), Color(0xFFF59E0B)],
                        ),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.diamond_rounded,
                            color: Colors.white,
                            size: 11,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            'PREMIUM',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.0,
                              fontSize: 9,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'FREE',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.0,
                          fontSize: 9,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '$welcomeMessage,',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                user.displayName ?? 'Quiz Champion',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.calendar_today_rounded,
                    color: Colors.white.withValues(alpha: 0.85),
                    size: 12,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Member since ${user.memberSince}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        AnimatedProgressRing(
          progress: user.levelProgress,
          centerText: 'LV ${user.level}',
          centerSubText: '${(user.levelProgress * 100).round()}%',
          size: 96,
          strokeWidth: 10,
        ),
      ],
    );
  }

  Widget _buildProgressRow(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.22),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.auto_awesome_rounded,
                    color: Colors.white,
                    size: 14,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'XP PROGRESS',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
              Text(
                '${user.xpPoints} / ${user.xpForNextLevel} XP',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Stack(
              children: [
                Container(
                  height: 8,
                  color: Colors.white.withValues(alpha: 0.18),
                ),
                FractionallySizedBox(
                  widthFactor: user.levelProgress,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.0, end: user.levelProgress),
                    duration: const Duration(milliseconds: 1400),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) {
                      return Container(
                        height: 8,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [AppColors.emerald300, AppColors.blue400],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.emerald300.withValues(
                                alpha: 0.6,
                              ),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsGrid(ThemeData theme) {
    final stats = <_StatCell>[
      _StatCell(
        icon: Icons.military_tech_rounded,
        label: 'Current Rank',
        value: user.rank ?? '#--',
        tint: const Color(0xFFFBBF24),
      ),
      _StatCell(
        icon: Icons.public_rounded,
        label: 'Global Rank',
        value: user.globalRank > 0 ? '#${user.globalRank}' : '#--',
        tint: const Color(0xFF60A5FA),
      ),
      _StatCell(
        icon: Icons.gps_fixed_rounded,
        label: 'Accuracy',
        value: '${(user.accuracy * 100).round()}%',
        tint: const Color(0xFF34D399),
      ),
      _StatCell(
        icon: Icons.bolt_rounded,
        label: 'Quiz Speed',
        value: user.quizSpeed > 0
            ? '${user.quizSpeed.toStringAsFixed(1)}s'
            : '—',
        tint: const Color(0xFFFCD34D),
      ),
      _StatCell(
        icon: Icons.quiz_rounded,
        label: 'Quizzes',
        value: '${user.totalQuizCompleted}',
        tint: const Color(0xFFA78BFA),
      ),
      _StatCell(
        icon: Icons.check_circle_rounded,
        label: 'Correct',
        value: '${user.correctAnswers}',
        tint: const Color(0xFF6EE7B7),
      ),
      _StatCell(
        icon: Icons.local_fire_department_rounded,
        label: 'Current Streak',
        value: '${user.currentStreak}d',
        tint: const Color(0xFFFB923C),
      ),
      _StatCell(
        icon: Icons.whatshot_rounded,
        label: 'Longest Streak',
        value: '${user.longestStreak}d',
        tint: const Color(0xFFF87171),
      ),
      _StatCell(
        icon: Icons.workspace_premium_rounded,
        label: 'Achievements',
        value: '${user.achievementCount}',
        tint: const Color(0xFF38BDF8),
      ),
      _StatCell(
        icon: Icons.star_rounded,
        label: 'XP Points',
        value: '${user.xpPoints}',
        tint: const Color(0xFFFACC15),
      ),
    ];

    // Make 3 rows × 3 columns clean. We have 10 - put 9 for a clean 3×3.
    final display = stats.take(9).toList();

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 1.05,
      ),
      itemCount: display.length,
      itemBuilder: (context, index) {
        return _StatCellWidget(cell: display[index], index: index);
      },
    );
  }
}

class _StatCell {
  final IconData icon;
  final String label;
  final String value;
  final Color tint;
  const _StatCell({
    required this.icon,
    required this.label,
    required this.value,
    required this.tint,
  });
}

class _StatCellWidget extends StatelessWidget {
  const _StatCellWidget({required this.cell, required this.index});
  final _StatCell cell;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.18),
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: cell.tint.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: [
                    BoxShadow(
                      color: cell.tint.withValues(alpha: 0.5),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(cell.icon, color: Colors.white, size: 15),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    cell.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    cell.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.78),
                      fontWeight: FontWeight.w600,
                      fontSize: 9.5,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ],
          ),
        )
        .animate(delay: (40 * index).ms)
        .fadeIn(duration: 350.ms)
        .moveY(begin: 8, end: 0, curve: Curves.easeOutCubic);
  }
}
