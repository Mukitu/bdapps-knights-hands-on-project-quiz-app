import 'package:flutter/material.dart';

import '../../utils/theme/app_colors.dart';

/// Compact Material 3 notice shown at the top of the Mobile Number
/// screen. Carries only the two required production strings:
///
///   * Robi & Airtel Only
///   * Subscription Charge: 2.78 BDT including VAT + SD + SC
///
/// No additional charging notes, no "wait for the SMS" copy, no
/// Bengali translation text — the previous informational hints were
/// removed to keep the surface premium and minimal. Any extra
/// description below the charging text is intentionally omitted.
///
/// Layout is centered (both axis horizontally for line 1, the
/// charge line breaks gracefully) to read as a single, calm
/// billing summary card rather than a wall of footnotes.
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
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.amber500.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.amber500.withValues(alpha: 0.32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Operator support note (single line, centered).
          Text(
            'Robi & Airtel Only',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w900,
              color: AppColors.slate900,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 6),
          // Subscription charge (single line, centered).
          Text(
            'Subscription Charge: 2.78 BDT including VAT + SD + SC',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.slate700,
            ),
          ),
          // Intentionally no further widgets below — the UI surface
          // ends here. No SMS-wait note, no Bangla translation, no
          // charging details, no extra description.
        ],
      ),
    );
  }
}
