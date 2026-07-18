import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:quiz_app/models/subscription_status.dart';
import 'package:quiz_app/pages/otp_verify_page.dart';
import 'package:quiz_app/providers/subscription_provider.dart';
import 'package:quiz_app/services/bdapps_service.dart';
import 'package:quiz_app/widgets/subscription/otp_input_field.dart';
import 'package:quiz_app/widgets/subscription/resend_countdown_button.dart';

/// Smoke tests for the in-app OTP verify screen. The OTP screen is
/// gated by `provider.pendingReferenceNo != null` — these tests
/// pre-seed the provider with a reference number so the page stays
/// mounted instead of bouncing back to /subscription.
class StubBdAppsService implements BdAppsService {
  SubscriberStatusResponse nextCheck = const SubscriberStatusResponse(
    version: '1.0',
    statusCode: 'S1000',
    statusDetail: 'ok',
    subscriptionStatus: 'UNREGISTERED',
  );

  OtpRequestResponse nextOtp = const OtpRequestResponse(
    version: '1.0',
    statusCode: 'S1000',
    statusDetail: 'OTP sent',
    referenceNo: 'ref-test-001',
  );

  OtpVerifyResponse nextVerify = const OtpVerifyResponse(
    version: '1.0',
    statusCode: 'S1000',
    statusDetail: 'Subscription activated',
    subscriptionStatus: 'REGISTERED',
    subscriberId: 'tel:8801777913760',
  );

  @override
  Future<SubscriberStatusResponse> getSubscriptionStatus({
    required String subscriberId,
  }) async {
    return nextCheck;
  }

  @override
  Future<SubscriptionResponse> unsubscribe({
    required String subscriberId,
  }) async {
    return const SubscriptionResponse(
      version: '1.0',
      statusCode: 'S1000',
      statusDetail: 'OK',
      subscriptionStatus: 'UNREGISTERED',
    );
  }

  @override
  Future<OtpRequestResponse> requestOtp({required String subscriberId}) async {
    return nextOtp;
  }

  @override
  Future<OtpVerifyResponse> verifyOtp({
    required String referenceNo,
    required String otp,
  }) async {
    return nextVerify;
  }

  @override
  Future<dynamic> noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

Widget _wrap(Widget child, SubscriptionProvider provider) {
  final router = GoRouter(
    initialLocation: '/subscription/otp',
    routes: [
      GoRoute(
        path: '/subscription',
        builder: (_, _) => const Scaffold(body: SizedBox.shrink()),
      ),
      GoRoute(path: '/subscription/otp', builder: (_, _) => child),
      GoRoute(
        path: '/home',
        builder: (_, _) => const Scaffold(body: SizedBox.shrink()),
      ),
    ],
  );
  return ChangeNotifierProvider<SubscriptionProvider>.value(
    value: provider,
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late SubscriptionProvider provider;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    provider = SubscriptionProvider(
      bdAppsService: StubBdAppsService(),
      prefs: prefs,
    );
  });

  Future<void> pumpOtpScreen(WidgetTester tester) async {
    await provider.requestOtp('01712345678');
    await tester.pumpWidget(_wrap(const OtpVerifyPage(), provider));
    // Drain the flutter_animate / countdown timers that fire on first
    // build so the widget-tester invariants don't trip on dispose.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
  }

  testWidgets('renders 6 OTP boxes, Verify CTA, and Resend button', (
    tester,
  ) async {
    await pumpOtpScreen(tester);

    expect(find.text('Enter verification code'), findsOneWidget);
    expect(find.byType(OtpInputField), findsOneWidget);
    expect(find.byType(ResendCountdownButton), findsOneWidget);
    expect(find.text('Verify'), findsOneWidget);
    // The mobile is rendered in a RichText (TextSpan), so the
    // finder has to look for the underlying Text widget. The
    // 'Change number' link uses an inline TextSpan with a
    // GestureDetector, which exposes itself as a Text widget too.
    expect(find.text('Change number'), findsOneWidget);
  });

  testWidgets('Resend button is enabled (no UI countdown)', (tester) async {
    await pumpOtpScreen(tester);

    // The new ResendCountdownButton exposes no timer UI — the button
    // is gated only on `!otpInFlight`. After `requestOtp` resolves
    // (which is how `pumpOtpScreen` set things up), the button is
    // immediately re-enabled. The PHP backend enforces the 30 s
    // cooldown on its side; the UI just shows a friendly button.
    final resendFinder = find.byType(ResendCountdownButton);
    expect(resendFinder, findsOneWidget);
    final innerTextButton = find.descendant(
      of: resendFinder,
      matching: find.byType(TextButton),
    );
    expect(innerTextButton, findsOneWidget);
    final button = tester.widget<TextButton>(innerTextButton);
    expect(
      button.onPressed,
      isNotNull,
      reason: 'Resend OTP must be enabled when no request is in flight',
    );
  });

  testWidgets('typing all 6 digits triggers verifyOtp and flips state', (
    tester,
  ) async {
    await pumpOtpScreen(tester);

    final textFields = find.byType(TextField);
    expect(textFields, findsNWidgets(6));
    for (var i = 0; i < 6; i++) {
      await tester.enterText(textFields.at(i), '${i + 1}');
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(
      provider.isSubscribed,
      isTrue,
      reason:
          'A successful verifyOtp must flip the user to '
          'REGISTERED',
    );
    expect(
      provider.pendingReferenceNo,
      isNull,
      reason: 'pending OTP state must be cleared on success',
    );
  });
}
