import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../app_route.dart';
import '../providers/subscription_provider.dart';
import '../utils/theme/app_colors.dart';
import '../widgets/common/brand_mark.dart';

/// Cold-launch screen.
///
/// Responsibilities:
///   1. Show the brand for ~1.5 s (minimum visual budget).
///   2. If we have a cached MSISDN / subscriberId, silently call
///      `check_subscription.php` and route directly to `/home` when
///      it says REGISTERED. Returning users never see the
///      subscription page again.
///   3. For brand-new installs (no cached identity) or confirmed
///      UNREGISTERED, route to `/subscription` for the in-app OTP
///      flow.
///
/// On a network blip we conservatively let the user land on the
/// dashboard — the dashboard's own re-verify will catch a real
/// cancellation on the next mount.
class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  static const Duration _minVisualDuration = Duration(milliseconds: 1500);

  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    // Defer the bootstrap call to the first frame so `context.read`
    // is safe to use (providers are attached during build, not in
    // `initState`).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_decideAndRoute());
    });
  }

  Future<void> _decideAndRoute() async {
    final started = DateTime.now();
    // The provider already absorbs network errors internally and
    // returns a verdict, so we don't catch here — letting real bugs
    // surface in the device log instead of swallowing them.
    final goHome = await context
        .read<SubscriptionProvider>()
        .bootstrapReturningUser();
    final elapsed = DateTime.now().difference(started);
    if (elapsed < _minVisualDuration) {
      await Future<void>.delayed(_minVisualDuration - elapsed);
    }
    if (!mounted || _navigated) return;
    _navigated = true;
    context.go(goHome ? AppRoute.home : AppRoute.subscription);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.emerald500.withValues(alpha: 0.18),
              AppColors.blue500.withValues(alpha: 0.10),
              Theme.of(context).colorScheme.surface,
            ],
            stops: const [0.0, 0.45, 1.0],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const BrandMark(size: 88)
                    .animate()
                    .scale(duration: 600.ms, curve: Curves.easeOutBack)
                    .then(delay: 100.ms)
                    .shimmer(color: Colors.white, duration: 1600.ms),
                const SizedBox(height: 28),
                Text(
                  'Quiz App BD',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.02,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
