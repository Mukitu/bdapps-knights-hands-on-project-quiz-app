import 'package:flutter/material.dart';

import '../../utils/theme/app_colors.dart';

/// Compact Material 3 notice shown at the top of the Mobile Number
/// screen. Carries only the two required production strings:
///
///   * Robi & Airtel Only
///   * Subscription Charge: 2 BDT/day + VAT
class OperatorNotice extends StatelessWidget {
  const OperatorNotice({super.key, this.mobileInput = ''});

  /// Retained for backwards compatibility with existing callsites.
  /// The widget is now stateless w.r.t. the user's input.
  final String mobileInput;

  /// Bounds-safe operator helper kept public so legacy callers do not
  /// regress. An input shorter than 3 chars returns `null`.
  static String? operatorFor(String input) {
    if (input.length < 3) return null;
    final prefix = input.substring(0, 3);
    switch (prefix) {
      case '018':
        return 'Robi';
      case '016':
        return 'Airtel';
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.amber500.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.amber500.withValues(alpha: 0.32),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: AppColors.amber600,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(
                'Robi & Airtel Only',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: AppColors.slate900,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Subscription Charge: 2 BDT/day + VAT',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.slate700,
            ),
          ),
        ],
      ),
    );
  }
}
