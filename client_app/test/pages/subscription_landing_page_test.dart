import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:quiz_app/models/subscription_status.dart';
import 'package:quiz_app/pages/subscription_landing_page.dart';
import 'package:quiz_app/providers/subscription_provider.dart';
import 'package:quiz_app/services/bdapps_service.dart';
import 'package:quiz_app/widgets/subscription/operator_notice.dart';

/// Smoke tests for the in-app subscription landing page. Verifies the
/// surface renders without throwing and exposes the user-facing
/// landmarks: the title, the operator notice, the mobile field, and the
/// Continue / Re-check status buttons. Network calls are scripted via
/// the [NoopBdAppsService] so the test never touches the real backend.
///
/// In the slim flow the **Continue** button is the single CTA: it does
/// the check_subscription → maybe-OTP transition in one tap. There is
/// no longer a separate "Send OTP" button.
class NoopBdAppsService implements BdAppsService {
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
    referenceNo: 'ref-smoke-1',
  );

  int checkCallCount = 0;
  int otpCallCount = 0;

  @override
  Future<SubscriberStatusResponse> getSubscriptionStatus({
    required String subscriberId,
  }) async {
    checkCallCount++;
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
    otpCallCount++;
    return nextOtp;
  }

  @override
  Future<OtpVerifyResponse> verifyOtp({
    required String referenceNo,
    required String otp,
  }) async {
    return const OtpVerifyResponse(
      version: '1.0',
      statusCode: 'S1000',
      statusDetail: 'Subscription activated',
      subscriptionStatus: 'REGISTERED',
      subscriberId: 'tel:8801777913760',
    );
  }

  @override
  Future<dynamic> noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

Widget _wrap(Widget child, SubscriptionProvider provider) {
  // Minimal GoRouter stub so `context.push` / `context.go` work in the
  // widget tests. Only one route is needed since the landing page
  // pushes to /subscription/otp, which is registered but never
  // actually rendered in these tests.
  final router = GoRouter(
    initialLocation: '/subscription',
    routes: [
      GoRoute(path: '/subscription', builder: (_, _) => child),
      GoRoute(
        path: '/subscription/otp',
        builder: (_, _) => const Scaffold(body: SizedBox.shrink()),
      ),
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
  late NoopBdAppsService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    service = NoopBdAppsService();
    provider = SubscriptionProvider(bdAppsService: service, prefs: prefs);
  });

  testWidgets('renders title, mobile field, both CTAs, and operator notice', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(const SubscriptionLandingPage(), provider));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));

    expect(find.text('Activate your subscription'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
    expect(find.text('Re-check status'), findsOneWidget);
    expect(find.byType(OperatorNotice), findsOneWidget);
    expect(find.text('Robi & Airtel Only'), findsOneWidget);
    expect(
      find.text('Subscription Charge: 2.78 BDT including VAT + SD + SC'),
      findsOneWidget,
    );
    // FAQ is gone — the page should fit on one screen.
    expect(find.text('Frequently asked questions'), findsNothing);
  });

  testWidgets('tapping Re-check with empty mobile shows an inline error', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(const SubscriptionLandingPage(), provider));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));

    await tester.ensureVisible(find.text('Re-check status'));
    await tester.pump();
    await tester.tap(find.text('Re-check status'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));

    expect(
      find.text('Enter a valid 10-digit BD mobile number.'),
      findsOneWidget,
      reason: 'invalid input must surface an inline validation error',
    );
    expect(provider.isSubscribed, isFalse);
    // No HTTP call must have been made on an invalid input.
    expect(service.checkCallCount, 0);
    expect(service.otpCallCount, 0);
  });

  testWidgets('tapping Continue with valid unregistered mobile triggers '
      'checkSubscription + auto-requestOtp', (tester) async {
    await tester.pumpWidget(_wrap(const SubscriptionLandingPage(), provider));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));

    await tester.enterText(find.byType(TextField).first, '1712345678');
    await tester.pump();

    await tester.ensureVisible(find.text('Continue'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    // Let the async chain run.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 100));

    // The new flow: Continue → checkSubscription → auto-requestOtp →
    // push to /subscription/otp. The pendingReferenceNo is what
    // proves the OTP call actually happened (the page then pushes to
    // the OTP route).
    expect(
      service.checkCallCount,
      1,
      reason: 'Continue must hit check_subscription exactly once',
    );
    expect(
      service.otpCallCount,
      1,
      reason: 'auto-OTP must fire when server says UNREGISTERED',
    );
    expect(provider.pendingReferenceNo, 'ref-smoke-1');
    expect(provider.pendingMobileForOtp, '01712345678');
    expect(provider.lastErrorMessage, isNull);
  });

  testWidgets('tapping Continue with a REGISTERED server response skips OTP '
      'and flips isSubscribed to true', (tester) async {
    service.nextCheck = const SubscriberStatusResponse(
      version: '1.0',
      statusCode: 'S1000',
      statusDetail: 'ok',
      subscriptionStatus: 'REGISTERED',
    );

    await tester.pumpWidget(_wrap(const SubscriptionLandingPage(), provider));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));

    await tester.enterText(find.byType(TextField).first, '1712345678');
    await tester.pump();

    await tester.ensureVisible(find.text('Continue'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 100));

    expect(service.checkCallCount, 1);
    expect(
      service.otpCallCount,
      0,
      reason: 'no OTP call needed for an already-registered user',
    );
    expect(provider.isSubscribed, isTrue);
    expect(
      provider.pendingReferenceNo,
      isNull,
      reason: 'no OTP was requested, so no referenceNo should be cached',
    );
  });
}
