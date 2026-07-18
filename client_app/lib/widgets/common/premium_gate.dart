import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../app_route.dart';
import '../../providers/subscription_provider.dart';
import '../../utils/theme/app_colors.dart';
import 'glass_card.dart';
import 'gradient_button.dart';

/// Wraps premium-only UI. Non-subscribed users see a friendly upsell
/// with a single button that pushes them into the in-app subscription
/// flow (`/subscription`) — no external browser, no redirects.
///
/// The whole subscription journey lives inside the app:
/// `/subscription` → `/subscription/otp`. The 4 PHP endpoints
/// (`send_otp.php`, `verify_otp.php`, `check_subscription.php`,
/// `unsubscribe.php`) are the single source of truth.
///
/// Use:
/// ```dart
/// PremiumGate(
///   child: AiChatWidget(),
/// )
/// ```
class PremiumGate extends StatelessWidget {
  final Widget child;
  final String featureName;

  const PremiumGate({
    super.key,
    required this.child,
    this.featureName = 'This feature',
  });

  @override
  Widget build(BuildContext context) {
    return Consumer<SubscriptionProvider>(
      builder: (context, provider, _) {
        if (provider.isSubscribed) return child;
        return _UpsellCard(featureName: featureName);
      },
    );
  }
}

class _UpsellCard extends StatelessWidget {
  final String featureName;

  const _UpsellCard({required this.featureName});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: GlassCard(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  gradient: AppColors.brandGradient,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.emerald500.withValues(alpha: 0.35),
                      blurRadius: 24,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  color: Colors.white,
                  size: 36,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                '$featureName requires bdapps Premium',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                'Activate bdapps Premium with a quick SMS verification '
                '— done inside the app, charged to your mobile '
                'operator bill.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 24),
              GradientButton(
                label: 'Activate subscription',
                icon: Icons.flash_on_rounded,
                onPressed: () => context.push(AppRoute.subscription),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
