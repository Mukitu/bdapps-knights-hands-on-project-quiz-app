import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../app_route.dart';
import '../../providers/subscription_provider.dart';
import '../../utils/theme/app_colors.dart';

/// Compact card that mirrors the current bdapps subscription state and
/// exposes Activate / Unsubscribe / Re-check actions.
///
/// The entire subscription lifecycle lives INSIDE the app — a
/// non-subscribed user tapping "Activate" is pushed into
/// `/subscription`, which kicks off the OTP flow through the
/// bdapps PHP endpoints. There is no external browser fallback.
class SubscriptionStatusCard extends StatefulWidget {
  const SubscriptionStatusCard({super.key});

  @override
  State<SubscriptionStatusCard> createState() => _SubscriptionStatusCardState();
}

class _SubscriptionStatusCardState extends State<SubscriptionStatusCard> {
  @override
  void initState() {
    super.initState();
    final provider = context.read<SubscriptionProvider>();
    provider.navigationRequest.addListener(_handleNavigationIntent);
  }

  @override
  void dispose() {
    final provider = context.read<SubscriptionProvider>();
    provider.navigationRequest.removeListener(_handleNavigationIntent);
    super.dispose();
  }

  void _handleNavigationIntent() {
    final provider = context.read<SubscriptionProvider>();
    final action = provider.navigationRequest.value;
    if (!mounted) return;
    if (action == SubscriptionNavAction.subscriptionRequired ||
        action == SubscriptionNavAction.mobileInput) {
      provider.navigationRequest.value = SubscriptionNavAction.none;
      context.go(AppRoute.subscription);
    } else if (action == SubscriptionNavAction.home) {
      provider.navigationRequest.value = SubscriptionNavAction.none;
      context.go(AppRoute.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<SubscriptionProvider>(
      builder: (context, provider, _) {
        final scheme = Theme.of(context).colorScheme;
        final isSubscribed = provider.isSubscribed;
        final accent = isSubscribed ? AppColors.emerald500 : AppColors.blue500;
        final iconBg = accent.withValues(alpha: 0.14);

        return InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: isSubscribed
              ? null
              : () => context.push(AppRoute.subscription),
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  accent.withValues(alpha: 0.10),
                  accent.withValues(alpha: 0.02),
                ],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: accent.withValues(alpha: 0.30),
                width: 1,
              ),
            ),
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    isSubscribed
                        ? Icons.verified_rounded
                        : Icons.workspace_premium_rounded,
                    color: accent,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isSubscribed
                            ? 'bdapps Premium — Active'
                            : 'Unlock bdapps Premium',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isSubscribed
                            ? 'Charged to your mobile operator bill.'
                            : 'Activate with SMS OTP — done in the app.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _ActionButton(provider: provider, isSubscribed: isSubscribed),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.provider, required this.isSubscribed});

  final SubscriptionProvider provider;
  final bool isSubscribed;

  @override
  Widget build(BuildContext context) {
    if (isSubscribed) {
      return FilledButton.icon(
        onPressed: provider.isLoading
            ? null
            : () async {
                final ok = await provider.unsubscribe();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok
                          ? 'Unsubscribed successfully.'
                          : 'Unsubscribe failed. Try again later.',
                    ),
                  ),
                );
              },
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.error,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          minimumSize: const Size(0, 36),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: const Icon(Icons.cancel_outlined, size: 16),
        label: const Text('Unsubscribe'),
      );
    }

    return FilledButton.icon(
      onPressed: provider.isLoading
          ? null
          : () => context.push(AppRoute.subscription),
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        minimumSize: const Size(0, 36),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: const Icon(Icons.flash_on_rounded, size: 16),
      label: const Text('Activate'),
    );
  }
}
