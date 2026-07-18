import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../app_route.dart';
import '../providers/subscription_provider.dart';
import '../utils/theme/app_motion.dart';
import '../widgets/common/brand_mark.dart';
import '../widgets/common/gradient_button.dart';
import '../widgets/subscription/mobile_input_field.dart';
import '../widgets/subscription/operator_notice.dart';

/// Mobile-number entry screen — the FIRST interactive page the user
/// sees after the splash.
///
/// The flow is intentionally simple and lives on a single screen
/// (no FAQ, no Use-saved-number affordance):
///
///   1. User types a 10-digit BD mobile (`1XXXXXXXXX`).
///   2. User taps **Continue** → `provider.checkSubscriptionForMobile(...)`
///      hits `POST /check_subscription.php`.
///   3a. Server says **REGISTERED** → snackbar "Welcome back!" → `/home`.
///   3b. Server says **UNREGISTERED** → auto-call
///      `provider.requestOtp(...)` and push to `/subscription/otp`.
///   3c. Server unreachable → snackbar "Could not reach the server.".
///
/// The same business logic and BDApps endpoints are used; only the
/// UI surface was trimmed for a premium, single-screen Material 3
/// layout.
class SubscriptionLandingPage extends StatefulWidget {
  const SubscriptionLandingPage({super.key});

  @override
  State<SubscriptionLandingPage> createState() =>
      _SubscriptionLandingPageState();
}

class _SubscriptionLandingPageState extends State<SubscriptionLandingPage> {
  /// Same regex the PHP backend uses to validate Bangladeshi mobile
  /// numbers (10 digits, leading 1, second digit 3-9).
  static final RegExp _bdMobileRe = RegExp(r'^1[3-9][0-9]{8}$');

  late final TextEditingController _mobileCtrl;
  String? _validationError;
  bool _isChecking = false;
  // Trigger for the input-field shake animation on error.
  int _shakeNonce = 0;

  @override
  void initState() {
    super.initState();
    // The field starts blank by default. We do not pre-fill from the
    // cached MSISDN: a freshly-installed APK from a third-party mirror
    // might come pre-populated with another user's number, which would
    // attach the subscription to the wrong account.
    _mobileCtrl = TextEditingController();
    _mobileCtrl.addListener(_onMobileChanged);
  }

  void _onMobileChanged() {
    if (_validationError != null && _isValid(_mobileCtrl.text)) {
      setState(() => _validationError = null);
    }
  }

  @override
  void dispose() {
    _mobileCtrl.dispose();
    super.dispose();
  }

  bool _isValid(String value) => _bdMobileRe.hasMatch(value.trim());

  Future<void> _onContinue() async {
    final value = _mobileCtrl.text.trim();
    if (!_isValid(value)) {
      setState(() {
        _validationError = 'Enter a valid 10-digit BD mobile number.';
        _shakeNonce++;
      });
      return;
    }
    await _runCheckAndRoute();
  }

  Future<void> _onRecheck() async {
    final value = _mobileCtrl.text.trim();
    if (!_isValid(value)) {
      setState(() {
        _validationError = 'Enter a valid 10-digit BD mobile number.';
        _shakeNonce++;
      });
      return;
    }
    await _runCheckAndRoute();
  }

  /// Shared implementation for [Continue] and [Re-check status]. Runs
  /// `check_subscription.php` and routes:
  ///   * REGISTERED → `/home` (with snackbar)
  ///   * UNREGISTERED → auto `send_otp.php` → push to `/subscription/otp`
  ///   * network error / invalid → snackbar or inline error
  Future<void> _runCheckAndRoute() async {
    setState(() {
      _isChecking = true;
      _validationError = null;
    });
    final provider = context.read<SubscriptionProvider>();
    final value = _mobileCtrl.text.trim();
    final mobile = '+880$value';

    // Step 1 — precheck: is this mobile already subscribed?
    final verdict = await provider.checkSubscriptionForMobile(mobile);

    if (!mounted) return;

    if (verdict.hadNetworkError) {
      setState(() => _isChecking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not reach the server. Please try again.'),
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }

    if (verdict.errorMessage != null && !verdict.isRegistered) {
      setState(() {
        _isChecking = false;
        _validationError = verdict.errorMessage;
        _shakeNonce++;
      });
      return;
    }

    if (verdict.isRegistered) {
      setState(() => _isChecking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Welcome back! Opening the dashboard…'),
          duration: Duration(seconds: 3),
        ),
      );
      context.go(AppRoute.home);
      return;
    }

    // Step 2 — not yet registered, auto-send OTP.
    final otpVerdict = await provider.requestOtp(mobile);
    if (!mounted) return;
    setState(() => _isChecking = false);

    if (otpVerdict.isRegistered) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("You're already subscribed. Opening the dashboard…"),
          duration: Duration(seconds: 3),
        ),
      );
      context.go(AppRoute.home);
      return;
    }
    if (otpVerdict.hadNetworkError) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not reach the server. Please try again.'),
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }
    if (otpVerdict.errorMessage != null) {
      setState(() {
        _validationError = otpVerdict.errorMessage;
        _shakeNonce++;
      });
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('OTP sent successfully.'),
        duration: Duration(seconds: 3),
      ),
    );
    context.push('${AppRoute.subscription}/otp');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final mobileField =
        MobileInputField(
              key: ValueKey('mobile_field_$_shakeNonce'),
              controller: _mobileCtrl,
              helperText: '10 digits, no leading 0.',
              errorText: _validationError,
              onChanged: (_) {},
            )
            .animate(key: ValueKey('shake_$_shakeNonce'))
            .shake(hz: 6, duration: 320.ms, curve: AppMotion.standard);

    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        title: const Text('Activate subscription'),
        titleSpacing: 16,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: BrandMark(size: 48)),
              const SizedBox(height: 12),
              Text(
                'Activate your subscription',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Enter your Robi or Airtel mobile number.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              const OperatorNotice(),
              const SizedBox(height: 16),
              mobileField,
              const SizedBox(height: 14),
              GradientButton(
                label: 'Continue',
                icon: Icons.arrow_forward_rounded,
                onPressed: _isChecking ? null : _onContinue,
                isLoading: _isChecking,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
              const SizedBox(height: 4),
              TextButton.icon(
                onPressed: _isChecking ? null : _onRecheck,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Re-check status'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  visualDensity: VisualDensity.compact,
                ),
              ),
              const Spacer(),
              Text(
                'By continuing you agree to BDApps Terms of Service.',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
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
