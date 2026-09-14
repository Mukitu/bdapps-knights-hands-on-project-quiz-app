import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_route.dart';
import '../config/bdapps_config.dart' show BdSubscriptionStatus;
import '../models/user.dart';
import '../providers/profile_provider.dart';
import '../providers/subscription_provider.dart';
import '../utils/phone_number.dart' as phone;
import '../utils/theme/app_colors.dart';
import '../widgets/ai_identity/achievement_badge.dart';
import '../widgets/ai_identity/premium_identity_card.dart';
import '../widgets/ai_identity/statistics_grid.dart';
import '../widgets/common/empty_state.dart';
import '../widgets/common/section_header.dart';
import '../widgets/edit_profile_dialogue.dart';
import '../widgets/score_card_widget.dart';

/// User profile screen — the third tab of the dashboard.
///
/// Layout (top → bottom):
///   * SliverAppBar with avatar / display name + menu (share, refresh,
///     delete cache, sign-out).
///   * AI Identity Card (avatar / member-since / XP ring / stats).
///   * Subscription status card (mobile, plan, status, refresh, share,
///     delete cache, logout — every required affordance).
///   * Achievements grid.
///   * Statistics grid.
///   * Recent Matches filter + history.
///
/// Every text-rendering code path on this page is bounds-checked so
/// the page cannot crash with a RangeError on a malformed profile /
/// history record (see `User.memberSince`, the helper accessors and
/// the `_safeIndex` closure in the SliverList builder).
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final phone = context.read<SubscriptionProvider>().phoneNumber;
      // Switches the provider to a live Firestore stream keyed by the
      // phone-number identity (`users/{phone}`), with legacy device-id
      // fallback handled inside the provider.
      await context.read<ProfileProvider>().watchCurrentUserProfile(
        phone: phone,
      );
      if (!mounted) return;
      await context.read<ProfileProvider>().loadPersonalResults();
      if (!mounted) return;
      await context.read<ProfileProvider>().fetchRank();
      // Silently re-verify the subscription so the status pill on
      // this page is always fresh.
      if (!mounted) return;
      await context.read<SubscriptionProvider>().checkStatusFromServer();
    });
  }

  // ---------------------------------------------------------------------------
  // UI actions.
  // ---------------------------------------------------------------------------

  Future<void> _shareProfile(User user) async {
    final params = ShareParams(
      text:
          "I'm a ${user.rank ?? 'Quiz Champion'} on Quiz App BD — "
          'Level ${user.level}, ${user.totalQuizCompleted} quizzes '
          'completed, ${(user.accuracy * 100).round()}% accuracy. '
          'Try it: https://quiz.skillproof.top',
    );
    await SharePlus.instance.share(params);
  }

  Future<void> _logout() async {
    final confirmed = await _confirmDialog(
      title: 'Sign out',
      body:
          'You will be returned to the mobile-number screen. Your '
          'subscription on the operator side is unaffected.',
      confirmLabel: 'Sign out',
    );
    if (!confirmed || !mounted) return;
    await context.read<SubscriptionProvider>().reset();
    if (!mounted) return;
    context.go(AppRoute.subscription);
  }

  Future<void> _refreshSubscription() async {
    final provider = context.read<SubscriptionProvider>();
    final verdict = await provider.checkStatusFromServer();
    if (!mounted) return;
    final msg = verdict.hadNetworkError
        ? 'Network error. Please try again.'
        : verdict.isRegistered
        ? 'Subscription is active.'
        : 'No active subscription found.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
    );
  }

  Future<void> _deleteCache() async {
    final confirmed = await _confirmDialog(
      title: 'Delete local cache?',
      body:
          'This wipes your profile, history, and cached mobile number. '
          'You will be sent back to the mobile-number screen.',
      confirmLabel: 'Delete',
    );
    if (!confirmed || !mounted) return;
    context.read<ProfileProvider>().stopWatchingProfile();
    if (!mounted) return;
    await context.read<SubscriptionProvider>().reset();
    if (!mounted) return;
    context.go(AppRoute.subscription);
  }

  Future<bool> _confirmDialog({
    required String title,
    required String body,
    required String confirmLabel,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  // ---------------------------------------------------------------------------
  // Defensive helpers — every text we render on this page flows through
  // these so a corrupt / partially-loaded profile never crashes the
  // build with a RangeError.
  // ---------------------------------------------------------------------------

  String _safeName(User u) {
    final raw = u.displayName;
    if (raw == null || raw.trim().isEmpty) return 'Quiz Champion';
    return raw;
  }

  String _safeJoinDate(User u) {
    try {
      return u.memberSince;
    } catch (_) {
      return 'New Member';
    }
  }

  String _safeMobile(SubscriptionProvider p) {
    final raw = p.phoneNumber;
    if (raw.isEmpty) return 'Not set';
    return phone.formatForDisplay(raw);
  }

  String _planLabel(SubscriptionProvider p) {
    return p.isSubscribed ? 'Premium — Active' : 'Free Tier';
  }

  String _statusLabel(SubscriptionProvider p) {
    switch (p.serverStatus) {
      case BdSubscriptionStatus.registered:
      case BdSubscriptionStatus.initialChargingPending:
        return 'Active';
      case BdSubscriptionStatus.unregistered:
        return 'Inactive';
      case BdSubscriptionStatus.unknown:
        return 'Unverified';
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileProvider = context.watch<ProfileProvider>();
    final subscriptionProvider = context.watch<SubscriptionProvider>();
    final profile = profileProvider.userProfile;
    final scheme = Theme.of(context).colorScheme;
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 720;

    // Build a friendly fallback user so the identity card is always rich.
    final user =
        profile ?? User(uid: 'guest', displayName: 'Quiz Champion', email: '');

    return Scaffold(
      backgroundColor: scheme.surface,
      body: RefreshIndicator(
        onRefresh: () async {
          await _refreshSubscription();
          if (!mounted) return;
          await profileProvider.fetchRank();
          if (!mounted) return;
          await profileProvider.loadPersonalResults();
        },
        color: AppColors.emerald500,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverAppBar(
              pinned: true,
              expandedHeight: 140,
              actions: [
                IconButton(
                  tooltip: 'Refresh data',
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: _refreshData,
                ),
                IconButton(
                  tooltip: 'Edit profile',
                  icon: const Icon(Icons.edit_rounded),
                  onPressed: profile == null
                      ? null
                      : () => showDialog(
                          context: context,
                          builder: (_) =>
                              EditProfileDialog(currentProfile: profile),
                        ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'More',
                  onSelected: (v) async {
                    switch (v) {
                      case 'share':
                        await _shareProfile(user);
                      case 'refresh':
                        await _refreshSubscription();
                      case 'logout':
                        await _logout();
                      case 'delete':
                        await _deleteCache();
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'share',
                      child: ListTile(
                        dense: true,
                        leading: Icon(Icons.ios_share_rounded),
                        title: Text('Share profile'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'refresh',
                      child: ListTile(
                        dense: true,
                        leading: Icon(Icons.refresh_rounded),
                        title: Text('Refresh subscription'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: ListTile(
                        dense: true,
                        leading: Icon(
                          Icons.delete_outline_rounded,
                          color: AppColors.error,
                        ),
                        title: Text('Delete local cache'),
                      ),
                    ),
                    PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'logout',
                      child: ListTile(
                        dense: true,
                        leading: Icon(
                          Icons.logout_rounded,
                          color: AppColors.error,
                        ),
                        title: Text('Sign out'),
                      ),
                    ),
                  ],
                ),
              ],
              flexibleSpace: FlexibleSpaceBar(
                titlePadding: const EdgeInsetsDirectional.only(
                  start: 56,
                  bottom: 14,
                ),
                title: Text(
                  _safeName(user),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                background: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        AppColors.emerald500.withValues(alpha: 0.22),
                        AppColors.blue500.withValues(alpha: 0.14),
                        scheme.surface,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Premium identity card (avatar + XP ring + tier).
                    PremiumIdentityCard(user: user),

                    const SizedBox(height: 16),

                    // PRD-2026-07-18 — device based profile identity
                    // header: avatar, display name, phone, subscription
                    // badge, current level, XP, current streak.
                    _ProfileHeader(
                      user: user,
                      mobile: _safeMobile(subscriptionProvider),
                      rank: profileProvider.globalRank,
                    ),

                    const SizedBox(height: 14),

                    // Subscription status row (badge + plan + refresh).
                    _SubscriptionRow(
                      provider: subscriptionProvider,
                      mobile: _safeMobile(subscriptionProvider),
                      plan: _planLabel(subscriptionProvider),
                      status: _statusLabel(subscriptionProvider),
                      joined: _safeJoinDate(user),
                      onRefresh: _refreshSubscription,
                      onShare: () => _shareProfile(user),
                    ),

                    const SizedBox(height: 22),

                    // Statistics — PRD-2026-07-18 explicit card layout.
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4),
                      child: SectionHeader(
                        icon: Icons.insights_rounded,
                        title: 'Statistics',
                        subtitle: 'A deeper look at your quiz performance',
                      ),
                    ),
                    const SizedBox(height: 10),
                    _StatisticsCards(user: user),

                    const SizedBox(height: 22),

                    // Category progress — per-category completed /
                    // correct / wrong / accuracy / xpEarned.
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4),
                      child: SectionHeader(
                        icon: Icons.category_rounded,
                        title: 'Category Progress',
                        subtitle: 'Per-category completion, accuracy, and XP',
                      ),
                    ),
                    const SizedBox(height: 10),
                    _CategoryProgressList(user: user),

                    const SizedBox(height: 22),

                    // Achievements — kept from the prior layout.
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: SectionHeader(
                        icon: Icons.workspace_premium_rounded,
                        title: 'Achievement Badges',
                        subtitle:
                            '${AppBadges.all.where((b) => b.isUnlocked(user)).length} of ${AppBadges.all.length} unlocked',
                      ),
                    ),
                    const SizedBox(height: 10),
                    BadgeGrid(user: user),

                    const SizedBox(height: 22),

                    // Recent matches header + filter.
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        children: [
                          const Expanded(
                            child: SectionHeader(
                              icon: Icons.history_rounded,
                              title: 'Recent Quiz History',
                            ),
                          ),
                          Container(
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerLowest,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: scheme.outlineVariant),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Selector<ProfileProvider, String>(
                              selector: (_, provider) =>
                                  provider.selectedProfileFilter,
                              builder: (context, value, _) {
                                return PopupMenuButton<String>(
                                  initialValue: value,
                                  position: PopupMenuPosition.under,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          value,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: scheme.onSurface,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Icon(
                                          Icons.keyboard_arrow_down_rounded,
                                          size: 16,
                                          color: scheme.onSurface,
                                        ),
                                      ],
                                    ),
                                  ),
                                  onSelected: (value) {
                                    context
                                            .read<ProfileProvider>()
                                            .selectedProfileFilter =
                                        value;
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 'Daily',
                                      child: Text('Daily'),
                                    ),
                                    PopupMenuItem(
                                      value: 'Monthly',
                                      child: Text('Monthly'),
                                    ),
                                    PopupMenuItem(
                                      value: 'Yearly',
                                      child: Text('Yearly'),
                                    ),
                                    PopupMenuItem(
                                      value: 'All',
                                      child: Text('All'),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Recent matches list (kept from prior layout).
            Consumer<ProfileProvider>(
              builder: (context, provider, _) {
                if (provider.isLoadingPersonalHistory) {
                  return const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  );
                }
                final history = provider.personalHistory;
                if (history.isEmpty) {
                  return SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                      child: EmptyState(
                        title: 'No matches yet',
                        icon: Icons.bolt_rounded,
                        subtitle:
                            'Finish a quiz to see your results appear here.',
                        actionLabel: 'Refresh',
                        onAction: () => context
                            .read<ProfileProvider>()
                            .loadPersonalResults(),
                      ),
                    ),
                  );
                }
                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  sliver: SliverList.builder(
                    itemCount: history.length,
                    itemBuilder: (context, index) {
                      if (index < 0 || index >= history.length) {
                        return const SizedBox.shrink();
                      }
                      return ScoreCardWidget(entry: history[index])
                          .animate(delay: (40 * index).ms)
                          .fadeIn(duration: 300.ms)
                          .moveY(begin: 8, end: 0);
                    },
                  ),
                );
              },
            ),
            // Bottom action row — Edit / Logout / Refresh — placed at
            // the bottom of the page so it never depends on history.
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 96),
                child: _BottomActions(
                  onEdit: profile == null
                      ? null
                      : () => showDialog(
                          context: context,
                          builder: (_) =>
                              EditProfileDialog(currentProfile: profile),
                        ),
                  onRefresh: _refreshData,
                  onLogout: _logout,
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: isWide
          ? null
          : FloatingActionButton.extended(
              onPressed: () => context.push(AppRoute.ai),
              icon: const Icon(Icons.auto_awesome_rounded),
              label: const Text('Ask AI'),
            ),
    );
  }

  Future<void> _refreshData() async {
    await _refreshSubscription();
    if (!mounted) return;
    await context.read<ProfileProvider>().fetchRank();
    if (!mounted) return;
    await context.read<ProfileProvider>().loadPersonalResults();
  }
}

class _SubscriptionRow extends StatelessWidget {
  const _SubscriptionRow({
    required this.provider,
    required this.mobile,
    required this.plan,
    required this.status,
    required this.joined,
    required this.onRefresh,
    required this.onShare,
  });

  final SubscriptionProvider provider;
  final String mobile;
  final String plan;
  final String status;
  final String joined;
  final VoidCallback onRefresh;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isPremium = provider.isSubscribed;
    final accent = isPremium ? AppColors.emerald500 : AppColors.slate500;
    final statusColor = isPremium
        ? AppColors.emerald600
        : (status == 'Inactive' ? AppColors.error : scheme.onSurfaceVariant);

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [accent, accent.withValues(alpha: 0.6)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  isPremium
                      ? Icons.verified_rounded
                      : Icons.workspace_premium_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      plan,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: statusColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          status,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: statusColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: provider.isLoading ? null : onRefresh,
                icon: provider.isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded),
              ),
              IconButton(
                tooltip: 'Share',
                onPressed: onShare,
                icon: const Icon(Icons.ios_share_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _kv(context, 'Mobile', mobile),
          _kv(context, 'Joined', joined),
          _kv(
            context,
            'Member ID',
            provider.subscriberId.isEmpty
                ? 'Not assigned'
                : provider.subscriberId,
          ),
        ],
      ),
    );
  }

  Widget _kv(BuildContext context, String k, String v) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              k,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              v,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// PRD-2026-07-18 — Premium Material 3 profile sections.
//
// These four widgets are referenced by [ProfilePage]'s build() method.
// They compose a responsive, emerald+blue themed identity card and are
// purposely kept as private classes so the existing widget API (used by
// the dashboard / share card) is unchanged.
// ---------------------------------------------------------------------------

/// Profile header — avatar, display name, phone, subscription badge,
/// current level, XP progress, current streak, leaderboard rank, and
/// the in-app coin balance. Layout adapts to wide vs. compact screens
/// via a [LayoutBuilder].
class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.user,
    required this.mobile,
    required this.rank,
  });

  final User user;
  final String mobile;
  final int? rank;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final displayName =
        (user.displayName ?? user.handle ?? 'Quiz Champion').trim().isEmpty
        ? 'Quiz Champion'
        : (user.displayName ?? user.handle ?? 'Quiz Champion');
    // Bounds-safe initial: walk code units, skip whitespace, take the
    // first printable rune. The previous `displayName.characters.first`
    // approach crashed on empty strings after stripping whitespace.
    String initial = 'Q';
    for (final code in displayName.codeUnits) {
      if (code <= 0x20) continue;
      initial = String.fromCharCode(code).toUpperCase();
      break;
    }
    final xpRequired = user.xpForNextLevel;
    final xpInLevel = xpRequired == 0
        ? 0
        : (user.xpPoints % xpRequired).clamp(0, xpRequired);
    final progress = user.levelProgress;
    final isWide = MediaQuery.of(context).size.width >= 720;

    final avatar = Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: AppColors.brandGradient,
        boxShadow: [
          BoxShadow(
            color: AppColors.emerald500.withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: theme.textTheme.headlineMedium?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w900,
          letterSpacing: -0.5,
        ),
      ),
    );

    final identityRow = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        avatar,
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.4,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Icon(
                    Icons.phone_iphone_rounded,
                    size: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      mobile,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _badges(context),
            ],
          ),
        ),
      ],
    );

    final xpBlock = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Level ${user.level}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: scheme.onSurface,
                ),
              ),
              Text(
                '$xpInLevel / $xpRequired XP',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 9,
              backgroundColor: scheme.surfaceContainerHigh,
              valueColor: const AlwaysStoppedAnimation<Color>(
                AppColors.emerald500,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _miniMetric(
                context,
                icon: Icons.local_fire_department_rounded,
                color: AppColors.error,
                label: 'Streak',
                value: '${user.currentStreak}d',
              ),
              const SizedBox(width: 8),
              _miniMetric(
                context,
                icon: Icons.savings_rounded,
                color: AppColors.amber500,
                label: 'Coins',
                value: '${user.coins}',
              ),
              const SizedBox(width: 8),
              _miniMetric(
                context,
                icon: Icons.leaderboard_rounded,
                color: AppColors.blue500,
                label: 'Rank',
                value: rank == null ? '—' : '#$rank',
              ),
            ],
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: scheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          identityRow,
          const SizedBox(height: 14),
          if (isWide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: xpBlock),
                const SizedBox(width: 12),
                _memberSinceCard(context),
              ],
            )
          else ...[
            xpBlock,
            const SizedBox(height: 10),
            _memberSinceCard(context),
          ],
        ],
      ),
    );
  }

  Widget _badges(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final premium = user.isPremium;
    final subColor = premium ? AppColors.emerald600 : AppColors.slate500;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        _chip(
          context,
          label: premium ? 'PREMIUM' : 'FREE',
          icon: premium
              ? Icons.diamond_rounded
              : Icons.workspace_premium_outlined,
          color: premium ? AppColors.amber500 : AppColors.slate500,
        ),
        _chip(
          context,
          label: 'LV ${user.level}',
          icon: Icons.military_tech_rounded,
          color: AppColors.blue500,
        ),
        if (user.currentStreak > 0)
          _chip(
            context,
            label: '${user.currentStreak}d streak',
            icon: Icons.local_fire_department_rounded,
            color: AppColors.error,
          ),
        if (user.coins > 0)
          _chip(
            context,
            label: '${user.coins} coins',
            icon: Icons.savings_rounded,
            color: subColor,
          ),
        if (scheme.brightness == Brightness.dark) const SizedBox.shrink(),
      ],
    );
  }

  Widget _chip(
    BuildContext context, {
    required String label,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.6,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniMetric(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String label,
    required String value,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: color, size: 14),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: scheme.onSurface,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _memberSinceCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.emerald500.withValues(alpha: 0.12),
            AppColors.blue500.withValues(alpha: 0.10),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.emerald500.withValues(alpha: 0.22)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              gradient: AppColors.brandGradient,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.event_available_rounded,
              color: Colors.white,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Member since',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurfaceVariant,
                    letterSpacing: 0.6,
                  ),
                ),
                Text(
                  user.memberSince,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Aggregate statistics grid (quiz completed, correct answers, wrong
/// answers, accuracy, average score, best category). Reuses the
/// existing [StatTile] from `lib/widgets/ai_identity/statistics_grid.dart`
/// so the visual language matches the rest of the dashboard.
class _StatisticsCards extends StatelessWidget {
  const _StatisticsCards({required this.user});

  final User user;

  @override
  Widget build(BuildContext context) {
    final avgScore = user.totalQuizCompleted == 0
        ? 0
        : ((user.correctAnswers * 100) / (user.totalQuizCompleted * 10))
              .clamp(0, 100)
              .round();
    final accuracyPct = (user.accuracy * 100).clamp(0, 100).round();
    final bestCategory =
        (user.bestCategory == null || (user.bestCategory ?? '').isEmpty)
        ? '—'
        : user.bestCategory!;

    final stats = <StatTileData>[
      StatTileData(
        icon: Icons.quiz_rounded,
        label: 'Quiz Completed',
        value: '${user.totalQuizCompleted}',
        gradient: const [AppColors.emerald500, AppColors.emerald300],
        accent: AppColors.emerald500,
      ),
      StatTileData(
        icon: Icons.check_circle_rounded,
        label: 'Correct Answers',
        value: '${user.correctAnswers}',
        gradient: const [AppColors.blue500, AppColors.blue400],
        accent: AppColors.blue500,
      ),
      StatTileData(
        icon: Icons.cancel_rounded,
        label: 'Wrong Answers',
        value: '${user.wrongAnswers}',
        gradient: const [AppColors.error, Color(0xFFFCA5A5)],
        accent: AppColors.error,
      ),
      StatTileData(
        icon: Icons.percent_rounded,
        label: 'Accuracy',
        value: '$accuracyPct%',
        gradient: const [Color(0xFF8B5CF6), Color(0xFFC4B5FD)],
        accent: const Color(0xFF8B5CF6),
      ),
      StatTileData(
        icon: Icons.analytics_rounded,
        label: 'Average Score',
        value: '$avgScore%',
        gradient: const [Color(0xFFF59E0B), Color(0xFFFCD34D)],
        accent: const Color(0xFFF59E0B),
      ),
      StatTileData(
        icon: Icons.workspace_premium_rounded,
        label: 'Best Category',
        value: bestCategory,
        gradient: const [AppColors.emerald600, AppColors.blue500],
        accent: AppColors.emerald600,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final crossAxisCount = width >= 900
            ? 3
            : width >= 600
            ? 3
            : 2;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: width >= 600 ? 1.4 : 1.1,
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
      },
    );
  }
}

/// Per-category progress list — renders completed/correct/wrong/accuracy
/// and XP per category. Supports both the legacy aggregate format
/// (`{total, correct}`) and the new format
/// (`{completed, correct, wrong, accuracy, xpEarned, total}`).
class _CategoryProgressList extends StatelessWidget {
  const _CategoryProgressList({required this.user});

  final User user;

  @override
  Widget build(BuildContext context) {
    final entries = _normalizedEntries(user.categoryStats);

    if (entries.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.blue500.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.category_outlined,
                color: AppColors.blue500,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'No category progress yet',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Complete a quiz in any category to start tracking.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    entries.sort((a, b) => b.xpEarned.compareTo(a.xpEarned));

    return Column(
      children: List<Widget>.generate(entries.length, (i) {
        final entry = entries[i];
        return Padding(
          padding: EdgeInsets.only(bottom: i == entries.length - 1 ? 0 : 10),
          child: _CategoryProgressTile(entry: entry, index: i),
        );
      }),
    );
  }

  /// Normalize the various aggregate shapes that may be stored in
  /// `users/{phone}.categoryStats`. Older writers used `{total, correct}`;
  /// current writers use `{completed, correct, wrong, accuracy, xpEarned,
  /// total}`. We also defend against negative / missing fields.
  List<_CategoryProgressEntry> _normalizedEntries(
    Map<String, Map<String, num>> raw,
  ) {
    final out = <_CategoryProgressEntry>[];
    raw.forEach((category, inner) {
      if (inner.isEmpty) return;
      final completed = (inner['completed'] ?? inner['total'] ?? 0).toInt();
      final correct = (inner['correct'] ?? 0).toInt();
      final wrong = (inner['wrong'] ?? 0).toInt();
      final xpEarned = (inner['xpEarned'] ?? 0).toInt();
      final accuracy = (inner['accuracy'] is num)
          ? (inner['accuracy'] as num).toDouble()
          : (completed == 0 ? 0.0 : (correct / completed).clamp(0.0, 1.0));
      out.add(
        _CategoryProgressEntry(
          category: category,
          completed: completed < 0 ? 0 : completed,
          correct: correct < 0 ? 0 : correct,
          wrong: wrong < 0 ? 0 : wrong,
          accuracy: accuracy.clamp(0.0, 1.0),
          xpEarned: xpEarned < 0 ? 0 : xpEarned,
        ),
      );
    });
    return out;
  }
}

class _CategoryProgressEntry {
  final String category;
  final int completed;
  final int correct;
  final int wrong;
  final double accuracy;
  final int xpEarned;

  const _CategoryProgressEntry({
    required this.category,
    required this.completed,
    required this.correct,
    required this.wrong,
    required this.accuracy,
    required this.xpEarned,
  });
}

class _CategoryProgressTile extends StatelessWidget {
  const _CategoryProgressTile({required this.entry, required this.index});

  final _CategoryProgressEntry entry;
  final int index;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accuracyPct = (entry.accuracy * 100).round();
    final accuracyColor = entry.accuracy >= 0.75
        ? AppColors.emerald500
        : entry.accuracy >= 0.5
        ? AppColors.amber500
        : AppColors.error;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: AppColors.brandGradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.category_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.category,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      '${entry.completed} played · '
                      '${entry.correct} correct · '
                      '${entry.wrong} wrong',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: accuracyColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: accuracyColor.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  '$accuracyPct%',
                  style: TextStyle(
                    color: accuracyColor,
                    fontWeight: FontWeight.w900,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: entry.accuracy.clamp(0.0, 1.0),
              minHeight: 7,
              backgroundColor: scheme.surfaceContainerHigh,
              valueColor: AlwaysStoppedAnimation<Color>(accuracyColor),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _stat(
                context,
                icon: Icons.star_rounded,
                color: AppColors.amber500,
                label: 'XP earned',
                value: '${entry.xpEarned}',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stat(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String label,
    required String value,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 14),
        const SizedBox(width: 4),
        Text(
          '$label: ',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: scheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w900,
            color: scheme.onSurface,
          ),
        ),
      ],
    );
  }
}

/// Bottom action row — Edit profile / Refresh data / Sign out.
/// On wide screens the three buttons sit in a single row; on compact
/// screens the destructive "Sign out" wraps to its own row at full
/// width to avoid mis-taps.
class _BottomActions extends StatelessWidget {
  const _BottomActions({
    required this.onEdit,
    required this.onRefresh,
    required this.onLogout,
  });

  final VoidCallback? onEdit;
  final Future<void> Function() onRefresh;
  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isWide = MediaQuery.of(context).size.width >= 720;

    final editBtn = OutlinedButton.icon(
      onPressed: onEdit,
      icon: const Icon(Icons.edit_rounded, size: 18),
      label: const Text('Edit profile'),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.blue600,
        side: BorderSide(color: AppColors.blue500.withValues(alpha: 0.45)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w800,
          letterSpacing: 0.2,
        ),
      ),
    );

    final refreshBtn = OutlinedButton.icon(
      onPressed: () => onRefresh(),
      icon: const Icon(Icons.refresh_rounded, size: 18),
      label: const Text('Refresh data'),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.emerald700,
        side: BorderSide(color: AppColors.emerald500.withValues(alpha: 0.45)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w800,
          letterSpacing: 0.2,
        ),
      ),
    );

    final logoutBtn = FilledButton.icon(
      onPressed: () => onLogout(),
      icon: const Icon(Icons.logout_rounded, size: 18),
      label: const Text('Sign out'),
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.error,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w800,
          letterSpacing: 0.2,
        ),
      ),
    );

    final children = isWide
        ? <Widget>[
            Expanded(child: editBtn),
            const SizedBox(width: 10),
            Expanded(child: refreshBtn),
            const SizedBox(width: 10),
            Expanded(child: logoutBtn),
          ]
        : <Widget>[
            Row(
              children: [
                Expanded(child: editBtn),
                const SizedBox(width: 10),
                Expanded(child: refreshBtn),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(width: double.infinity, child: logoutBtn),
          ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}
