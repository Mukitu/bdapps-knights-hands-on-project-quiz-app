import 'package:flutter/material.dart';

import '../../utils/theme/app_colors.dart';

/// A simple "Resend OTP" text button.
///
/// **No countdown UI is shown.** The button is enabled whenever the
/// network is not busy. The PHP backend enforces its own cooldown so
/// spamming the button is harmless — the user simply sees a brief
/// inline error from the provider.
///
/// This keeps the OTP screen fast and uncluttered: a single CTA the
/// user can tap whenever they need another code.
class ResendCountdownButton extends StatelessWidget {
  const ResendCountdownButton({
    super.key,
    required this.canResend,
    required this.onResend,
  });

  /// True when the button is interactive. Typically bound to
  /// `!provider.otpInFlight`.
  final bool canResend;
  final VoidCallback onResend;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = canResend ? 'Resend OTP' : 'Sending…';
    final tint = canResend ? AppColors.emerald700 : scheme.onSurfaceVariant;
    return Center(
      child: TextButton.icon(
        onPressed: canResend ? onResend : null,
        icon: Icon(Icons.refresh_rounded, size: 18, color: tint),
        label: Text(
          label,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: tint,
          ),
        ),
      ),
    );
  }
}
