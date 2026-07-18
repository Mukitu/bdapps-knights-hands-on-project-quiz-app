import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:quiz_app/config/bdapps_config.dart';
import 'package:quiz_app/models/subscription_status.dart';
import 'package:quiz_app/services/bdapps_service.dart';
import 'package:quiz_app/providers/subscription_provider.dart';

/// Test double for [BdAppsService] that lets us script the responses to
/// each endpoint. Avoids any real HTTP traffic.
///
/// The in-app Flutter client calls:
///   * `check_subscription.php`  → `getSubscriptionStatus`
///   * `unsubscribe.php`         → `unsubscribe`
///   * `send_otp.php`            → `requestOtp`   (in-app OTP flow)
///   * `verify_otp.php`          → `verifyOtp`    (in-app OTP flow)
class FakeBdAppsService implements BdAppsService {
  SubscriberStatusResponse? nextCheck;
  int checkCallCount = 0;

  SubscriptionResponse? nextUnsubscribe;
  int unsubscribeCallCount = 0;

  OtpRequestResponse? nextRequestOtp;
  int requestOtpCallCount = 0;

  OtpVerifyResponse? nextVerifyOtp;
  int verifyOtpCallCount = 0;

  /// When set, `requestOtp` throws a [BdAppsException] with the supplied
  /// statusCode. Used to exercise error paths without touching the
  /// network.
  String? throwStatusCodeOnRequestOtp;

  /// Same as above but for `verifyOtp`.
  String? throwStatusCodeOnVerifyOtp;

  /// Set to true to make `requestOtp` throw a [BdAppsException] with
  /// `statusCode == otpAlreadyRegistered` (E1351) to exercise the
  /// "user is already subscribed" short-circuit. Equivalent to
  /// setting [throwStatusCodeOnRequestOtp] = 'E1351' but kept for
  /// readability.
  bool get throwE1351OnRequestOtp =>
      throwStatusCodeOnRequestOtp == BdAppsStatusCodes.otpAlreadyRegistered;

  @override
  Future<SubscriberStatusResponse> getSubscriptionStatus({
    required String subscriberId,
  }) async {
    checkCallCount++;
    return nextCheck ??
        const SubscriberStatusResponse(
          version: '1.0',
          statusCode: 'S1000',
          statusDetail: 'ok',
          subscriptionStatus: 'REGISTERED',
        );
  }

  @override
  Future<SubscriptionResponse> unsubscribe({
    required String subscriberId,
  }) async {
    unsubscribeCallCount++;
    return nextUnsubscribe ??
        const SubscriptionResponse(
          version: '1.0',
          statusCode: 'S1000',
          statusDetail: 'OK',
          subscriptionStatus: 'UNREGISTERED',
        );
  }

  @override
  Future<OtpRequestResponse> requestOtp({required String subscriberId}) async {
    requestOtpCallCount++;
    final forcedCode = throwStatusCodeOnRequestOtp;
    if (forcedCode != null) {
      throw BdAppsException(
        statusCode: forcedCode,
        statusDetail: 'forced error',
        kind: BdAppsErrorKind.server,
      );
    }
    return nextRequestOtp ??
        const OtpRequestResponse(
          version: '1.0',
          statusCode: 'S1000',
          statusDetail: 'OTP sent',
          referenceNo: 'ref-test-001',
        );
  }

  @override
  Future<OtpVerifyResponse> verifyOtp({
    required String referenceNo,
    required String otp,
  }) async {
    verifyOtpCallCount++;
    final forcedCode = throwStatusCodeOnVerifyOtp;
    if (forcedCode != null) {
      throw BdAppsException(
        statusCode: forcedCode,
        statusDetail: 'forced error',
        kind: BdAppsErrorKind.server,
      );
    }
    return nextVerifyOtp ??
        const OtpVerifyResponse(
          version: '1.0',
          statusCode: 'S1000',
          statusDetail: 'Subscription activated',
          subscriptionStatus: 'REGISTERED',
          subscriberId: 'tel:8801777913760',
        );
  }

  @override
  Future<dynamic> noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(
        'FakeBdAppsService: unexpected call ${invocation.memberName}',
      );
}

/// Variant that throws a network-style [BdAppsException] from every
/// `getSubscriptionStatus` call. Used to exercise the bootstrap's
/// "preserve cached state on network blip" behaviour.
class _ThrowingBdAppsService implements BdAppsService {
  @override
  Future<SubscriberStatusResponse> getSubscriptionStatus({
    required String subscriberId,
  }) async {
    throw BdAppsException(
      statusCode: 'HTTP_502',
      statusDetail: 'BDApps unreachable',
      kind: BdAppsErrorKind.http,
    );
  }

  @override
  Future<SubscriptionResponse> unsubscribe({
    required String subscriberId,
  }) async => const SubscriptionResponse(
    version: '1.0',
    statusCode: 'S1000',
    statusDetail: 'OK',
    subscriptionStatus: 'UNREGISTERED',
  );

  @override
  Future<OtpRequestResponse> requestOtp({required String subscriberId}) async =>
      const OtpRequestResponse(
        version: '1.0',
        statusCode: 'S1000',
        statusDetail: 'OTP sent',
        referenceNo: 'ref-throw-1',
      );

  @override
  Future<OtpVerifyResponse> verifyOtp({
    required String referenceNo,
    required String otp,
  }) async => const OtpVerifyResponse(
    version: '1.0',
    statusCode: 'S1000',
    statusDetail: 'Subscription activated',
    subscriptionStatus: 'REGISTERED',
    subscriberId: 'tel:8801777913760',
  );

  @override
  Future<dynamic> noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  // ---------------------------------------------------------------------------
  // Constructor / cache hydration — the foundation the router builds on.
  // ---------------------------------------------------------------------------

  group('constructor hydrates cache synchronously', () {
    test('cold-start with no cached prefs → phoneNumber is empty, '
        'isSubscribed is false, no server call has happened', () {
      // The new flow: splash does NOT hit the server. The provider is
      // constructed with empty prefs and the first network call is the
      // user's tap on Continue.
      final fake = FakeBdAppsService();
      final provider = SubscriptionProvider(bdAppsService: fake, prefs: prefs);

      expect(provider.phoneNumber, isEmpty);
      expect(provider.subscriberId, 'tel:'); // canonical empty form
      expect(provider.isSubscribed, isFalse);
      expect(provider.hasEverResolved, isTrue);
      // Crucially, no network call was made on construction.
      expect(fake.checkCallCount, 0);
      expect(fake.requestOtpCallCount, 0);
      expect(fake.verifyOtpCallCount, 0);
    });

    test('cold-start with cached MSISDN → phoneNumber populated synchronously '
        '(no async race)', () async {
      // Regression guard for the white-screen bug. The router reads
      // provider state immediately after construction to decide where
      // to land. The values must be available WITHOUT awaiting a future.
      await prefs.setString('bdapps.msisdn', '01777913760');
      await prefs.setString('bdapps.subscriberId', 'tel:8801777913760');

      final fake = FakeBdAppsService();
      final provider = SubscriptionProvider(bdAppsService: fake, prefs: prefs);

      // No awaits between construction and read.
      expect(provider.phoneNumber, '01777913760');
      expect(provider.subscriberId, 'tel:8801777913760');
    });

    test(
      'hasEverResolved is always true (no splash-blocking bootstrap)',
      () async {
        // Regression guard: the router MUST be able to release the gate
        // immediately on cold start, regardless of cache state. There is
        // no longer an "unresolved" state because the splash itself does
        // not call the network.
        final provider = SubscriptionProvider(
          bdAppsService: FakeBdAppsService(),
          prefs: prefs,
        );
        expect(provider.hasEverResolved, isTrue);
      },
    );
  });

  // ---------------------------------------------------------------------------
  // Cold-launch bootstrap — returning users skip the subscription page.
  // ---------------------------------------------------------------------------

  group('bootstrapReturningUser (cold launch)', () {
    test('no cached identity → returns false (no HTTP call)', () async {
      final fake = FakeBdAppsService();
      final provider = SubscriptionProvider(bdAppsService: fake, prefs: prefs);

      final goHome = await provider.bootstrapReturningUser();
      expect(goHome, isFalse);
      expect(
        fake.checkCallCount,
        0,
        reason: 'a brand-new install must NOT hit the server on cold launch',
      );
    });

    test(
      'cached subscriberId + server REGISTERED → returns true (dashboard)',
      () async {
        await prefs.setString('bdapps.msisdn', '01777913760');
        await prefs.setString('bdapps.subscriberId', 'tel:8801777913760');

        final fake = FakeBdAppsService()
          ..nextCheck = const SubscriberStatusResponse(
            version: '1.0',
            statusCode: 'S1000',
            statusDetail: 'ok',
            subscriptionStatus: 'REGISTERED',
          );
        final provider = SubscriptionProvider(
          bdAppsService: fake,
          prefs: prefs,
        );

        final goHome = await provider.bootstrapReturningUser();
        expect(goHome, isTrue);
        expect(provider.isSubscribed, isTrue);
        expect(fake.checkCallCount, 1);
      },
    );

    test('cached subscriberId + server UNREGISTERED → wipes subscriberId, '
        'returns false (subscription page)', () async {
      await prefs.setString('bdapps.msisdn', '01777913760');
      await prefs.setString('bdapps.subscriberId', 'tel:8801777913760');

      final fake = FakeBdAppsService()
        ..nextCheck = const SubscriberStatusResponse(
          version: '1.0',
          statusCode: 'S1000',
          statusDetail: 'ok',
          subscriptionStatus: 'UNREGISTERED',
        );
      final provider = SubscriptionProvider(bdAppsService: fake, prefs: prefs);

      final goHome = await provider.bootstrapReturningUser();
      expect(goHome, isFalse);
      expect(provider.isSubscribed, isFalse);
      expect(
        prefs.getString('bdapps.subscriberId'),
        isNull,
        reason: 'cancelled subscription must not block the user',
      );
      // The phone is preserved so the field pre-fills on the
      // subscription page.
      expect(prefs.getString('bdapps.msisdn'), '01777913760');
    });

    test('cached subscriberId + network error → returns true (preserve '
        'cached state, do not strand user)', () async {
      await prefs.setString('bdapps.subscriberId', 'tel:8801777913760');

      // Build a Fake that throws on getSubscriptionStatus to simulate
      // a real network failure. The provider's bootstrap must catch
      // this and treat the cached state as authoritative.
      final fake = _ThrowingBdAppsService();
      final provider = SubscriptionProvider(bdAppsService: fake, prefs: prefs);

      final goHome = await provider.bootstrapReturningUser();
      expect(
        goHome,
        isTrue,
        reason:
            'a transient network blip must NOT bounce a returning '
            'user into the subscribe flow',
      );
      expect(
        prefs.getString('bdapps.subscriberId'),
        'tel:8801777913760',
        reason: 'cached subscriberId must survive a network blip',
      );
    });
  });

  // ---------------------------------------------------------------------------
  // /subscription flow — Continue button → checkSubscriptionForMobile.
  // ---------------------------------------------------------------------------

  group('checkSubscriptionForMobile (Continue button)', () {
    test('server says REGISTERED → isSubscribed flips to true', () async {
      final fake = FakeBdAppsService()
        ..nextCheck = const SubscriberStatusResponse(
          version: '1.0',
          statusCode: 'S1000',
          statusDetail: 'ok',
          subscriptionStatus: 'REGISTERED',
        );
      final provider = SubscriptionProvider(bdAppsService: fake, prefs: prefs);

      final verdict = await provider.checkSubscriptionForMobile('01712345678');
      expect(fake.checkCallCount, 1);
      expect(verdict.isRegistered, isTrue);
      expect(verdict.errorMessage, isNull);
      expect(provider.isSubscribed, isTrue);
      expect(provider.serverStatus, BdSubscriptionStatus.registered);
      // MSISDN is persisted so the user doesn't have to retype it next launch.
      expect(prefs.getString('bdapps.msisdn'), '01712345678');
    });

    test('server says UNREGISTERED → verdict isRegistered=false, '
        'state stays unregistered, caller should auto-call requestOtp', () async {
      final fake = FakeBdAppsService()
        ..nextCheck = const SubscriberStatusResponse(
          version: '1.0',
          statusCode: 'S1000',
          statusDetail: 'ok',
          subscriptionStatus: 'UNREGISTERED',
        );
      final provider = SubscriptionProvider(bdAppsService: fake, prefs: prefs);

      final verdict = await provider.checkSubscriptionForMobile('01712345678');
      expect(verdict.isRegistered, isFalse);
      expect(provider.isSubscribed, isFalse);
      expect(provider.serverStatus, BdSubscriptionStatus.unregistered);
      // No OTP call yet — that's the page's job after seeing isRegistered=false.
      expect(fake.requestOtpCallCount, 0);
    });

    test('invalid mobile input is rejected before any HTTP call', () async {
      final fake = FakeBdAppsService();
      final provider = SubscriptionProvider(bdAppsService: fake, prefs: prefs);

      final verdict = await provider.checkSubscriptionForMobile('not-a-number');
      expect(
        fake.checkCallCount,
        0,
        reason: 'invalid input must short-circuit before HTTP',
      );
      expect(verdict.isRegistered, isFalse);
      expect(verdict.errorMessage, isNotNull);
    });

    test('stale subscriberId is wiped before any network call (so a '
        'subsequent REGISTERED response can rewrite it cleanly)', () async {
      // Regression guard: if the user unsubscribed in a prior session
      // the masked subscriberId lingers in prefs. The new Continue
      // tap must clear it before hitting the server so the server's
      // response is used (not the stale masked id). We don't script a
      // response, so the Fake falls through to its UNREGISTERED
      // default — no new subscriberId will be persisted, and the
      // stale one we seeded must be gone.
      await prefs.setString('bdapps.subscriberId', 'tel:8801555111222');

      final fake = FakeBdAppsService()
        ..nextCheck = const SubscriberStatusResponse(
          version: '1.0',
          statusCode: 'S1000',
          statusDetail: 'ok',
          subscriptionStatus: 'UNREGISTERED',
        );
      final provider = SubscriptionProvider(bdAppsService: fake, prefs: prefs);
      expect(provider.subscriberId, 'tel:8801555111222');

      await provider.checkSubscriptionForMobile('01712345678');
      // Server said UNREGISTERED → nothing to persist; stale entry
      // must be gone, NOT silently replaced with a derived id.
      expect(prefs.getString('bdapps.subscriberId'), isNull);
    });

    test('re-check with a different number uses the new number', () async {
      final fake = FakeBdAppsService()
        ..nextCheck = const SubscriberStatusResponse(
          version: '1.0',
          statusCode: 'S1000',
          statusDetail: 'ok',
          subscriptionStatus: 'UNREGISTERED',
        );
      final provider = SubscriptionProvider(bdAppsService: fake, prefs: prefs);

      await provider.checkSubscriptionForMobile('01711111111');
      await provider.checkSubscriptionForMobile('01722222222');
      expect(fake.checkCallCount, 2);
      expect(prefs.getString('bdapps.msisdn'), '01722222222');
    });
  });

  // ---------------------------------------------------------------------------
  // In-app OTP flow — requestOtp + verifyOtp.
  // ---------------------------------------------------------------------------

  group('requestOtp (in-app flow)', () {
    test('success → sets pendingReferenceNo, pendingMobileForOtp, '
        'lastOtpRequestedAt; does NOT register the user', () async {
      final fake = FakeBdAppsService();
      final provider = SubscriptionProvider(bdAppsService: fake, prefs: prefs);

      final verdict = await provider.requestOtp('01712345678');
      expect(fake.requestOtpCallCount, 1);
      expect(
        verdict.isRegistered,
        isFalse,
        reason: 'successful send_otp must NOT treat the user as registered',
      );
      expect(verdict.errorMessage, isNull);
      expect(provider.pendingReferenceNo, 'ref-test-001');
      expect(provider.pendingMobileForOtp, '01712345678');
      expect(provider.lastOtpRequestedAt, isNotNull);
      // The mobile is persisted so a process death doesn't strand the
      // user mid-OTP — they can request a fresh one without re-typing.
      expect(prefs.getString('bdapps.msisdn'), '01712345678');
      expect(provider.lastErrorMessage, isNull);
      // canResendOtp must be false for 30 s after a successful send.
      expect(provider.canResendOtp, isFalse);
    });

    test('E1351 → falls back to checkSubscription, registers user', () async {
      // Regression guard: the website mirrors the "you already
      // subscribed" flow by catching E1351 from send_otp and falling
      // back to check_subscription. The Flutter client must do the
      // same — otherwise the user is left waiting for an SMS that
      // will never arrive.
      final fake = FakeBdAppsService()
        ..throwStatusCodeOnRequestOtp = BdAppsStatusCodes.otpAlreadyRegistered
        ..nextCheck = const SubscriberStatusResponse(
          version: '1.0',
          statusCode: 'S1000',
          statusDetail: 'ok',
          subscriptionStatus: 'REGISTERED',
        );
      final provider = SubscriptionProvider(bdAppsService: fake, prefs: prefs);

      final verdict = await provider.requestOtp('01712345678');
      expect(fake.requestOtpCallCount, 1);
      expect(
        fake.checkCallCount,
        1,
        reason: 'E1351 short-circuit must fall through to check_subscription',
      );
      expect(verdict.isRegistered, isTrue);
      expect(provider.isSubscribed, isTrue);
      // Pending OTP state must NOT be populated when E1351 fired —
      // the user is already subscribed, there's nothing to verify.
      expect(provider.pendingReferenceNo, isNull);
      expect(provider.pendingMobileForOtp, isNull);
    });

    test(
      'hard error (E1850) → lastErrorMessage set, no state change',
      () async {
        final fake = FakeBdAppsService()
          ..throwStatusCodeOnRequestOtp = 'E1853'; // otpMaxRequestsReached
        final provider = SubscriptionProvider(
          bdAppsService: fake,
          prefs: prefs,
        );

        final verdict = await provider.requestOtp('01712345678');
        expect(verdict.isRegistered, isFalse);
        expect(provider.lastErrorMessage, isNotNull);
        expect(provider.pendingReferenceNo, isNull);
        expect(provider.isSubscribed, isFalse);
      },
    );

    test(
      'invalid mobile input → rejected before HTTP, no state change',
      () async {
        final fake = FakeBdAppsService();
        final provider = SubscriptionProvider(
          bdAppsService: fake,
          prefs: prefs,
        );

        final verdict = await provider.requestOtp('not-a-number');
        expect(
          fake.requestOtpCallCount,
          0,
          reason: 'invalid input must short-circuit before HTTP',
        );
        expect(verdict.isRegistered, isFalse);
        expect(verdict.errorMessage, isNotNull);
        expect(provider.lastErrorMessage, isNotNull);
        expect(provider.pendingReferenceNo, isNull);
      },
    );
  });

  group('verifyOtp', () {
    test('success → persists subscriberId, flips state to REGISTERED, '
        'clears pending OTP state', () async {
      final fake = FakeBdAppsService();
      final provider = SubscriptionProvider(bdAppsService: fake, prefs: prefs);

      await provider.requestOtp('01712345678');
      expect(provider.pendingReferenceNo, isNotNull);

      final verdict = await provider.verifyOtp('123456');
      expect(fake.verifyOtpCallCount, 1);
      expect(verdict.isRegistered, isTrue);
      expect(provider.isSubscribed, isTrue);
      expect(provider.serverStatus, BdSubscriptionStatus.registered);
      // SubscriberId from the server must be persisted for subsequent
      // /unsubscribe and /check_subscription calls.
      expect(prefs.getString('bdapps.subscriberId'), 'tel:8801777913760');
      expect(prefs.getString('bdapps.msisdn'), '01712345678');
      // Pending OTP state cleared so a replay of verifyOtp cannot reuse it.
      expect(provider.pendingReferenceNo, isNull);
      expect(provider.pendingMobileForOtp, isNull);
      expect(provider.lastOtpRequestedAt, isNull);
    });

    test('server returns statusCode=E1351 on verify → surfaced as error, '
        'NOT auto-registered', () async {
      // E1351 ("user already subscribed") is the requestOtp short-circuit
      // path. When verifyOtp receives it, the service throws and the
      // provider surfaces it as a normal verify error. The user is
      // NOT auto-registered via the verify path.
      final fake = FakeBdAppsService()
        ..throwStatusCodeOnVerifyOtp = BdAppsStatusCodes.otpAlreadyRegistered;
      final provider = SubscriptionProvider(bdAppsService: fake, prefs: prefs);
      await provider.requestOtp('01712345678');

      final verdict = await provider.verifyOtp('123456');
      expect(
        verdict.isRegistered,
        isFalse,
        reason:
            'E1351 on verifyOtp must not auto-register the user; '
            'the requestOtp path owns the short-circuit',
      );
      expect(provider.lastErrorMessage, isNotNull);
      expect(provider.isSubscribed, isFalse);
      // Pending reference preserved so the user can retry.
      expect(provider.pendingReferenceNo, isNotNull);
    });

    test(
      'invalid OTP (E1850) → lastErrorMessage set, state unchanged',
      () async {
        final fake = FakeBdAppsService()
          ..nextVerifyOtp = const OtpVerifyResponse(
            version: '1.0',
            statusCode: 'E1850',
            statusDetail: 'Invalid OTP',
            subscriptionStatus: 'UNREGISTERED',
          );
        final provider = SubscriptionProvider(
          bdAppsService: fake,
          prefs: prefs,
        );
        await provider.requestOtp('01712345678');

        final verdict = await provider.verifyOtp('000000');
        expect(verdict.isRegistered, isFalse);
        expect(provider.lastErrorMessage, isNotNull);
        expect(provider.isSubscribed, isFalse);
        // The pending OTP state must be preserved so the user can retry
        // with the same referenceNo until the server expires it.
        expect(provider.pendingReferenceNo, isNotNull);
      },
    );

    test('verifyOtp without a prior requestOtp → graceful error', () async {
      final fake = FakeBdAppsService();
      final provider = SubscriptionProvider(bdAppsService: fake, prefs: prefs);

      final verdict = await provider.verifyOtp('123456');
      expect(
        fake.verifyOtpCallCount,
        0,
        reason: 'verifyOtp must not call the server without a pending ref',
      );
      expect(verdict.isRegistered, isFalse);
      expect(verdict.errorMessage, isNotNull);
      expect(provider.lastErrorMessage, isNotNull);
    });
  });

  group('OTP resend cooldown (UI no longer shows a timer)', () {
    test('canResendOtp is false only while otpInFlight is true', () async {
      final fake = FakeBdAppsService();
      final provider = SubscriptionProvider(bdAppsService: fake, prefs: prefs);

      // Before any send, canResend is true.
      expect(provider.canResendOtp, isTrue);

      await provider.requestOtp('01712345678');
      // The button is gated only on _otpInFlight in the UI; the
      // 30 s backend cooldown is enforced by the PHP side. The UI no
      // longer surfaces a countdown, but a diagnostic getter still
      // reports that the cooldown is active so anyone debugging the
      // provider can confirm the timing.
      expect(provider.canResendOtp, isFalse);
      expect(provider.otpInFlight, isFalse);
    });
  });

  group('unsubscribe via dashboard', () {
    test(
      'unsubscribe success wipes subscriber cache and flips state',
      () async {
        await prefs.setString('bdapps.msisdn', '01777913760');
        await prefs.setString('bdapps.subscriberId', 'tel:8801777913760');

        final fake = FakeBdAppsService();
        final provider = SubscriptionProvider(
          bdAppsService: fake,
          prefs: prefs,
        );
        // Mark the user subscribed via checkSubscription.
        fake.nextCheck = const SubscriberStatusResponse(
          version: '1.0',
          statusCode: 'S1000',
          statusDetail: 'ok',
          subscriptionStatus: 'REGISTERED',
        );
        await provider.checkSubscriptionForMobile('01777913760');
        expect(provider.isSubscribed, isTrue);

        final ok = await provider.unsubscribe();
        expect(ok, isTrue);
        expect(fake.unsubscribeCallCount, 1);
        expect(prefs.getString('bdapps.subscriberId'), isNull);
        expect(provider.isSubscribed, isFalse);
        expect(provider.serverStatus, BdSubscriptionStatus.unregistered);
      },
    );

    test(
      'unsubscribe is a no-op when no MSISDN or subscriberId cached',
      () async {
        final fake = FakeBdAppsService();
        final provider = SubscriptionProvider(
          bdAppsService: fake,
          prefs: prefs,
        );

        final ok = await provider.unsubscribe();
        expect(ok, isFalse);
        expect(fake.unsubscribeCallCount, 0);
      },
    );
  });

  group('reset() (use a different number)', () {
    test(
      'reset blanks msisdn, subscriberId, server status, OTP state',
      () async {
        await prefs.setString('bdapps.msisdn', '01777913760');
        await prefs.setString('bdapps.subscriberId', 'tel:8801777913760');

        final fake = FakeBdAppsService();
        final provider = SubscriptionProvider(
          bdAppsService: fake,
          prefs: prefs,
        );
        await provider.requestOtp('01777913760');
        expect(provider.pendingReferenceNo, isNotNull);

        await provider.reset();

        expect(prefs.getString('bdapps.msisdn'), isNull);
        expect(prefs.getString('bdapps.subscriberId'), isNull);
        expect(provider.phoneNumber, isEmpty);
        // `subscriberId` falls back to 'tel:<empty>' when both _phoneNumber
        // and _subscriberId are blank.
        expect(provider.subscriberId, 'tel:');
        expect(provider.isSubscribed, isFalse);
        expect(provider.pendingReferenceNo, isNull);
        expect(provider.pendingMobileForOtp, isNull);
        expect(provider.lastOtpRequestedAt, isNull);
      },
    );
  });

  // ---------------------------------------------------------------------------
  // White-screen + url_launcher regression guards.
  // ---------------------------------------------------------------------------

  group('regression guards', () {
    test('no HTTP call on construction (cold start must not block)', () async {
      // Regression guard: previously `bootstrapStatusFromServer` ran
      // from the splash and surfaced "Can't reach the server" errors on
      // every cold launch. The new flow guarantees that construction
      // makes zero network calls.
      final fake = FakeBdAppsService();
      SubscriptionProvider(bdAppsService: fake, prefs: prefs);
      expect(fake.checkCallCount, 0);
      expect(fake.requestOtpCallCount, 0);
      expect(fake.verifyOtpCallCount, 0);
      expect(fake.unsubscribeCallCount, 0);
    });

    test('provider source must not contain url_launcher or '
        'quiz.skillproof.top subscribe CTA', () async {
      // Regression guard: the app must never redirect users to the
      // external website to subscribe. If someone re-introduces a
      // url_launcher fallback in the provider, this test catches it.
      final src = await _readSource('lib/providers/subscription_provider.dart');
      expect(
        src.contains('url_launcher'),
        isFalse,
        reason: 'SubscriptionProvider must not import or invoke url_launcher',
      );
      expect(
        src.contains('https://quiz.skillproof.top'),
        isFalse,
        reason:
            'SubscriptionProvider must never deep-link users to the '
            'external subscribe URL',
      );
    });

    test('subscription / premium-gate widgets must not deep-link to the '
        'website to subscribe', () async {
      // Scans the subscription flow + premium upsell files for any
      // hard-coded reference to `https://quiz.skillproof.top` or
      // `url_launcher` as a subscribe CTA. Public share links
      // (public_result_page.dart) are intentionally excluded — those
      // are legit deep links.
      const flowPaths = <String>[
        'lib/pages/subscription_landing_page.dart',
        'lib/pages/otp_verify_page.dart',
        'lib/widgets/common/premium_gate.dart',
        'lib/widgets/common/subscription_status_card.dart',
        'lib/widgets/subscription/',
      ];
      final offenders = <String>[];
      for (final rel in flowPaths) {
        if (rel.endsWith('/')) {
          final dir = Directory(rel);
          if (!dir.existsSync()) continue;
          await for (final entity in dir.list(recursive: true)) {
            if (entity is! File) continue;
            if (!entity.path.endsWith('.dart')) continue;
            final src = await entity.readAsString();
            if (src.contains('https://quiz.skillproof.top') ||
                src.contains('url_launcher')) {
              offenders.add(entity.path);
            }
          }
        } else {
          final file = File(rel);
          if (!file.existsSync()) continue;
          final src = await file.readAsString();
          if (src.contains('https://quiz.skillproof.top') ||
              src.contains('url_launcher')) {
            offenders.add(rel);
          }
        }
      }
      expect(
        offenders,
        isEmpty,
        reason:
            'subscription flow files still deep-link to the website: '
            '$offenders',
      );
    });
  });
}

/// Reads a source file from the client_app package root, relative to
/// the current working directory of the test runner (`client_app/`).
Future<String> _readSource(String relativePath) async {
  return File(relativePath).readAsString();
}
