import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../app_route.dart';
import '../providers/subscription_provider.dart';
import '../utils/phone_number.dart' as phone;
import '../utils/theme/app_colors.dart';
import '../utils/theme/app_motion.dart';
import '../widgets/common/brand_mark.dart';
import '../widgets/common/gradient_button.dart';
import '../widgets/subscription/otp_input_field.dart';
import '../widgets/subscription/resend_countdown_button.dart';

/// OTP entry screen — the second step of the in-app subscription
/// flow.
///
/// The page is intentionally minimal:
///
///   * Brand mark + title "Enter verification code"
///   * Subtitle "Sent to +880 …" + a "Change number" link that pops
///     back to the landing page (the mobile there is pre-filled from
///     `provider.pendingMobileForOtp`).
///   * 6-box [OtpInputField] with focus chain + paste handling.
///   * [GradientButton] "Verify" wired to `provider.verifyOtp`.
///   * [ResendCountdownButton] with 30s ticking cooldown.
///   * Inline error band driven by `provider.lastErrorMessage`.
///
/// There is **no** permanent "We sent an SMS" banner — the user gets
/// a one-shot 3-second [SnackBar] from the previous page (or the
/// resend button).
///
/// On success the screen `context.go`s to `/home` and surfaces a
/// "Subscription activated." snackbar. On failure the OTP boxes are
/// cleared and the field shakes once.
class OtpVerifyPage extends StatefulWidget {
  const OtpVerifyPage({super.key});

  @override
  State<OtpVerifyPage> createState() => _OtpVerifyPageState();
}

class _OtpVerifyPageState extends State<OtpVerifyPage> {
  final GlobalKey<OtpInputFieldState> _otpKey = GlobalKey<OtpInputFieldState>();

  /// Tracks which 6-digit strings we've already submitted so a
  /// `onCompleted` replay (e.g. the user backspaces and re-types the
  /// same OTP) doesn't trigger a duplicate verify call.
  String? _lastSubmittedOtp;

  /// Drives the input field shake animation. Bumped every time the
  /// user submits an OTP that the server rejected.
  int _errorNonce = 0;

  /// True while the screen has never been mounted with a valid
  /// pending reference number — used to short-circuit straight back
  /// to the landing page in `initState`.
  bool _shouldBounce = false;

  @override
  void initState() {
    super.initState();
    // If the user cold-deep-linked into this page without going
    // through "Send OTP" first there's nothing to verify against.
    // Bounce them back to /subscription in a post-frame callback so
    // the router is ready to receive the new location.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<SubscriptionProvider>();
      if (provider.pendingReferenceNo == null) {
        setState(() => _shouldBounce = true);
        context.go(AppRoute.subscription);
      }
    });
  }

  String _formatMobile(String raw) => phone.stripToUiDigits(raw);

  /// Validate the OTP shape — exactly 6 digits, nothing else. Defends
  /// against IME state races that could otherwise submit a partial or
  /// non-numeric string.
  bool _isOtpShape(String s) {
    if (s.length != 6) return false;
    for (final c in s.codeUnits) {
      if (c < 0x30 || c > 0x39) return false;
    }
    return true;
  }

  Future<void> _onCompleted(String otp) async {
    if (!_isOtpShape(otp)) return;
    if (otp == _lastSubmittedOtp) return;
    if (context.read<SubscriptionProvider>().otpInFlight) return;
    _lastSubmittedOtp = otp;

    final provider = context.read<SubscriptionProvider>();
    final verdict = await provider.verifyOtp(otp);
    if (!mounted) return;

    if (verdict.isRegistered) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Subscription activated.'),
          duration: Duration(seconds: 3),
        ),
      );
      context.go(AppRoute.home);
      return;
    }

    // Server rejected the OTP (or the network failed). Reset the
    // boxes so the user can retry, and shake the field to draw
    // attention to the inline error.
    _otpKey.currentState?.clear();
    setState(() {
      _errorNonce++;
      _lastSubmittedOtp = null;
    });
  }

  Future<void> _onResend() async {
    final provider = context.read<SubscriptionProvider>();
    final mobile = provider.pendingMobileForOtp;
    if (mobile == null || mobile.isEmpty) {
      // Defensive: shouldn't happen because the redirect guard
      // ensures we have a pending reference. If it does, bounce
      // back so the user can re-enter their number.
      context.go(AppRoute.subscription);
      return;
    }
    final verdict = await provider.requestOtp(mobile);
    if (!mounted) return;

    if (verdict.isRegistered) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("You're already subscribed. Opening the app…"),
          duration: Duration(seconds: 3),
        ),
      );
      context.go(AppRoute.home);
      return;
    }
    if (verdict.errorMessage != null) {
      // Don't navigate; the inline error band below the input will
      // surface this. We deliberately do NOT push another snackbar.
      setState(() => _errorNonce++);
      return;
    }
    // Success: clear any leftover digits so the user types fresh.
    _otpKey.currentState?.clear();
    _lastSubmittedOtp = null;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('OTP sent successfully.'),
        duration: Duration(seconds: 3),
      ),
    );
  }

  void _onChangeNumber() {
    context.read<SubscriptionProvider>().clearOtpState();
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SubscriptionProvider>();
    final scheme = Theme.of(context).colorScheme;
    final pendingMobile = provider.pendingMobileForOtp ?? '';
    final hasError = provider.lastErrorMessage != null;

    if (_shouldBounce) {
      // Render an empty placeholder while the post-frame callback
      // navigates away. Avoids a flash of the OTP UI for deep-link
      // bounces.
      return const Scaffold(
        backgroundColor: Colors.white,
        body: SizedBox.shrink(),
      );
    }

    final otpField =
        OtpInputField(
              key: _otpKey,
              length: 6,
              autofocus: true,
              error: hasError,
              onCompleted: _onCompleted,
            )
            .animate(key: ValueKey('otp_shake_$_errorNonce'))
            .shake(hz: 6, duration: 320.ms, curve: AppMotion.standard);

    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        title: const Text('Verify OTP'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: _onChangeNumber,
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: BrandMark(size: 56)),
              const SizedBox(height: 18),
              Text(
                'Enter verification code',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 8),
              RichText(
                textAlign: TextAlign.center,
                text: TextSpan(
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                  children: [
                    const TextSpan(text: 'Sent to '),
                    TextSpan(
                      text: pendingMobile.isEmpty
                          ? '+880 —'
                          : '+880 ${_formatMobile(pendingMobile)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate900,
                      ),
                    ),
                    const TextSpan(text: '. '),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: GestureDetector(
                        onTap: _onChangeNumber,
                        child: Text(
                          'Change number',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: AppColors.emerald700,
                                decoration: TextDecoration.underline,
                                decorationColor: AppColors.emerald700,
                              ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              otpField,
              if (hasError) ...[
                const SizedBox(height: 14),
                _InlineError(message: provider.lastErrorMessage!),
              ],
              const SizedBox(height: 24),
              GradientButton(
                label: 'Verify',
                icon: Icons.verified_rounded,
                isLoading: provider.otpInFlight,
                onPressed: hasError || provider.otpInFlight
                    ? null
                    : () {
                        final value = _otpKey.currentState?.currentValue ?? '';
                        if (_isOtpShape(value)) {
                          _onCompleted(value);
                        }
                      },
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
              ),
              const SizedBox(height: 8),
              ResendCountdownButton(
                canResend: !provider.otpInFlight,
                onResend: _onResend,
              ),
              const SizedBox(height: 16),
              Text(
                'Standard SMS rates may apply.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.error.withValues(alpha: 0.20)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 18, color: scheme.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.error,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
