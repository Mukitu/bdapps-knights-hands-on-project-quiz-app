import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../app_route.dart';
import '../providers/profile_provider.dart';
import '../providers/quiz_provider.dart';
import '../providers/scoreboard_provider.dart';
import '../providers/subscription_provider.dart';
import '../utils/logger.dart';
import '../widgets/common/sidebar_shell.dart';
import 'category_page.dart';
import 'profile_page.dart';
import 'scoreboard_page.dart';

/// Main app shell — categories, leaderboard, profile.
///
/// Every time this page mounts (cold launch, or returning from a
/// background state) it re-verifies the subscription with the
/// server. If the subscription has lapsed since the last check we
/// route the user back to `/subscription-required` — never let a
/// stale local cache grant premium on its own.
///
/// PRD-2026-07-18: also propagates the bound phone number into the
/// quiz / scoreboard / profile providers so the Firestore doc id is
/// always `users/{phone}` (the device-based-profile standard).
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _currentIndex = 0;
  bool _hasVerifiedOnMount = false;

  final List<Widget> _pages = [
    const CategoryPage(),
    const ScoreboardPage(),
    const ProfilePage(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      unawaited(_verifyOnMount());
      await _propagatePhoneIdentity();
    });
  }

  /// Push the bound phone (from [SubscriptionProvider]) into the
  /// quiz / scoreboard / profile providers. This is the seam that
  /// makes every subsequent Firestore write address `users/{phone}`
  /// instead of the legacy device-id key.
  Future<void> _propagatePhoneIdentity() async {
    if (!mounted) return;
    final sub = context.read<SubscriptionProvider>();
    final phone = sub.phoneNumber.trim();
    final quiz = context.read<QuizProvider>();
    final sb = context.read<ScoreboardProvider>();
    final profile = context.read<ProfileProvider>();
    if (phone.isNotEmpty) {
      quiz.phoneUserId = phone;
      sb.phoneUserId = phone;
    }
    // Re-bind the profile stream against the phone-keyed doc id, with
    // graceful fallback to the device key.
    await profile.watchCurrentUserProfile(phone: phone);
  }

  /// Re-check the subscription with the server on every dashboard
  /// mount. This is the single source of truth for "is this user
  /// still subscribed?". Network failures keep the user on the
  /// dashboard (we don't want to bounce them mid-quiz just because
  /// the operator's getStatus endpoint blipped); a confirmed
  /// UNREGISTERED, however, immediately drops them back to
  /// `/subscription-required`.
  Future<void> _verifyOnMount() async {
    if (_hasVerifiedOnMount) return;
    _hasVerifiedOnMount = true;
    if (!mounted) return;
    final provider = context.read<SubscriptionProvider>();
    try {
      final verdict = await provider.checkStatusFromServer();
      if (!mounted) return;
      AppLogger.info(
        '[home] dashboard re-verify → '
        'registered=${verdict.isRegistered} '
        'hadNetworkError=${verdict.hadNetworkError} '
        'error=${verdict.errorMessage ?? "none"}',
      );
      if (!verdict.isRegistered && !verdict.hadNetworkError) {
        // Subscription has lapsed since the splash confirmed it.
        // Force the user back to the in-app subscribe screen.
        context.go(AppRoute.subscription);
      }
    } catch (e, st) {
      AppLogger.error(
        '[home] dashboard re-verify crashed',
        error: e,
        stackTrace: st,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SidebarShell(
      currentIndex: _currentIndex,
      onDestinationSelected: (value) => setState(() => _currentIndex = value),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.04),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: KeyedSubtree(
          key: ValueKey(_currentIndex),
          child: _pages[_currentIndex],
        ),
      ),
    );
  }
}
