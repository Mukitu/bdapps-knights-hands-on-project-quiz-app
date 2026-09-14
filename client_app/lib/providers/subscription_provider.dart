import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/bdapps_config.dart';
import '../models/subscription_status.dart';
import '../services/bdapps_service.dart';
import '../services/firestore_service.dart';
import '../utils/logger.dart';
import '../utils/phone_number.dart' as phone;

/// Subscription state for the in-app BDApps OTP flow.
///
/// # Source of truth
///
/// `isSubscribed` is the **single** boolean the router and the UI
/// care about. It is derived from `_serverStatus`, which is updated
/// only by direct responses from `check_subscription.php` /
/// `verify_otp.php`. The provider does **not** cache a local
/// "premium" boolean independently of the server.
///
/// # Cold launch
///
/// The splash screen does not call any provider method. The first
/// interactive screen after the splash is `/subscription`, which
/// shows the mobile-number input. Only when the user taps
/// **Continue** does the Flutter client hit the server. This is
/// what `checkSubscriptionForMobile(...)` is for:
///
///   1. validates the mobile,
///   2. calls `POST /check_subscription.php` with `user_mobile`,
///   3. returns a [SubscriptionVerdict] whose `isRegistered` flag
///      tells the caller whether to skip the OTP and go straight
///      to `/home`, or auto-call `requestOtp` and push to
///      `/subscription/otp`.
///
/// # In-app subscription flow
///
/// `requestOtp(mobile)` → `POST /send_otp.php`
/// `verifyOtp(otp)`     → `POST /verify_otp.php`
/// `unsubscribe()`      → `POST /unsubscribe.php`
///
/// The OTP reference number and the mobile it was requested for are
/// cached in memory only — never persisted — so killing the app
/// mid-OTP forces a fresh request on next launch, matching the
/// behaviour of `quiz.skillproof.top` (the website mirrors this
/// in-app flow).
///
/// # Removed (vs. the old Firebase-Auth era)
///
/// The previous implementation owned:
///   * `sendOtp(phone)` / `verifyOtp(otp)`  → REMOVED. The flow is
///     now in-app via `requestOtp` / `verifyOtp` below; the website
///     mirrors the same PHP endpoints.
///   * `_mirrorToFirestore(status)`          → REMOVED. There is no
///     Firebase Auth user to mirror to. The PHP endpoint IS the
///     single source of truth.
///   * `clearLocalCache()` invoked by an auth logout → kept, but
///     repurposed as a "use a different number" reset.
///
/// # State machine
///
/// ```
///   app launch
///      └─ /splash (brand only, no network)         → /subscription
///
///   /subscription (user types mobile, taps Continue)
///      ├─ checkSubscriptionForMobile(mobile)
///
///         ├─ REGISTERED                              → /home
///         └─ UNREGISTERED                            → auto requestOtp
///                                                       → /subscription/otp
///
///   /subscription/otp (user types OTP, taps Verify)
///      ├─ verifyOtp
///         ├─ success                                 → /home
///         └─ failure                                 → inline error + shake
///
///   unsubscribe()                                    → /subscription
///   reset()                                          → /subscription
/// ```
///
/// PRD-2026-07-18 device-based profile integration: every successful
/// subscription flip also mirrors `(phone, subscriberId, status)`
/// onto the `users/{phone}` Firestore document so the profile,
/// leaderboard, and category progress can find the user.
///
/// # Construction safety
///
/// `_phoneNumber` and `_subscriberId` are read from
/// `SharedPreferences` synchronously in the constructor so the
/// router can decide whether to bounce a returning user to `/home`
/// based on the cached value. The first network round-trip is
/// owned exclusively by the `/subscription` page.
class SubscriptionProvider extends ChangeNotifier {
  SubscriptionProvider({
    BdAppsService? bdAppsService,
    SharedPreferences? prefs,
    FirestoreService? firestoreService,
  }) : _service = bdAppsService ?? BdAppsService(),
       _prefs = prefs,
       _firestoreService = firestoreService,
       _phoneNumber = prefs?.getString(_kPrefsPhone) ?? '',
       _subscriberId = prefs?.getString(_kPrefsSubscriber) ?? '' {
    _bootstrapCompleter.complete();
  }

  final BdAppsService _service;
  final FirestoreService? _firestoreService;
  SharedPreferences? _prefs;

  /// `subscriptionStatus` returned by `check_subscription.php`.
  /// The ONLY field that drives [isSubscribed].
  BdSubscriptionStatus _serverStatus = BdSubscriptionStatus.unknown;
  BdSubscriptionStatus get serverStatus => _serverStatus;

  /// True when the server has explicitly put the user in an active
  /// subscription state in a recent response. Currently this is true
  /// for either:
  ///   * `REGISTERED` — the steady-state active subscription, OR
  ///   * `INITIAL CHARGING PENDING` — bdapps has accepted the OTP and
  ///     created the subscription record but the first charge has not
  ///     yet completed; the user must still be allowed into the
  ///     dashboard during this brief window.
  ///
  /// No other status (UNREGISTERED, FAILED, NOT_SUBSCRIBED, …) is
  /// treated as subscribed. Derived from [_serverStatus] via
  /// [BdSubscriptionStatus.isActive], never cached as a separate
  /// boolean.
  bool get isSubscribed => _serverStatus.isActive;

  /// Cached MSISDN (local form `01XXXXXXXXX`). Used both for input
  /// pre-fill and to call `check_subscription.php` on bootstrap.
  String _phoneNumber;
  String get phoneNumber => _phoneNumber;

  /// The masked `subscriberId` last returned by the server. Persisted
  /// across launches; we use it as the canonical identifier on
  /// subsequent calls.
  String _subscriberId;
  String get subscriberId =>
      _subscriberId.isNotEmpty ? _subscriberId : 'tel:$_phoneNumber';

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  /// The most recent status verdict. Useful for diagnostics.
  SubscriptionVerdict? _lastVerdict;
  SubscriptionVerdict? get lastVerdict => _lastVerdict;

  /// One-shot navigation requests the provider raises when the
  /// server flips state. Widgets listen via `addListener`.
  final ValueNotifier<SubscriptionNavAction> navigationRequest =
      ValueNotifier<SubscriptionNavAction>(SubscriptionNavAction.none);

  /// Always true. The router no longer blocks on bootstrap — the
  /// `/subscription` page is reachable from cold launch even
  /// without a network call. Retained as a public getter for
  /// backwards compatibility with existing tests.
  bool _hasEverResolved = true;
  bool get hasEverResolved => _hasEverResolved;

  // ---------------------------------------------------------------------------
  // OTP flow state — only ever held in memory; never persisted to
  // SharedPreferences. Killing the app mid-OTP forces a fresh request,
  // which matches the behaviour of the website.
  // ---------------------------------------------------------------------------

  /// The masked reference number returned by `send_otp.php`. Held in
  /// memory only — never persisted — so a process death invalidates
  /// the OTP challenge.
  String? _pendingReferenceNo;
  String? get pendingReferenceNo => _pendingReferenceNo;

  /// The mobile number the OTP was sent to. Held in memory only.
  String? _pendingMobileForOtp;
  String? get pendingMobileForOtp => _pendingMobileForOtp;

  /// Timestamp the OTP was last successfully sent. Used to drive the
  /// 30-second resend cooldown the user sees on the OTP screen.
  DateTime? _lastOtpRequestedAt;
  DateTime? get lastOtpRequestedAt => _lastOtpRequestedAt;

  /// True while a `requestOtp` or `verifyOtp` network call is in
  /// flight. The OTP screen disables the relevant CTA while true.
  bool _otpInFlight = false;
  bool get otpInFlight => _otpInFlight;

  /// Last surfaced error message from any of the OTP / verify /
  /// check_subscription calls. Pages read this to render an inline
  /// error band. Cleared on the next successful call.
  String? _lastErrorMessage;
  String? get lastErrorMessage => _lastErrorMessage;

  /// True when the most recent `requestOtp` produced a fresh OTP that
  /// the UI has not yet acknowledged with a snackbar. Cleared when the
  /// caller consumes the flag via [consumeOtpRequestJustSucceeded].
  bool _otpRequestJustSucceeded = false;
  bool get otpRequestJustSucceeded => _otpRequestJustSucceeded;
  void consumeOtpRequestJustSucceeded() {
    if (!_otpRequestJustSucceeded) return;
    _otpRequestJustSucceeded = false;
  }

  /// True when a fresh OTP can be requested. The OTP screen no longer
  /// surfaces a countdown to the user — the button is gated only on
  /// `_otpInFlight`. The PHP backend enforces its own cooldown; this
  /// getter remains for any diagnostic surface.
  bool get canResendOtp {
    if (_otpInFlight) return false;
    final last = _lastOtpRequestedAt;
    if (last == null) return true;
    return DateTime.now().difference(last) >= const Duration(seconds: 30);
  }

  final Completer<void> _bootstrapCompleter = Completer<void>();

  /// Future that completes once the provider has at least read its
  /// local cache (not necessarily hit the server).
  Future<void> get ready => _bootstrapCompleter.future;

  // ---------------------------------------------------------------------------
  // Persistence — we only ever persist the **server's** verdict, never a
  // local boolean.
  // ---------------------------------------------------------------------------

  static const _kPrefsPhone = 'bdapps.msisdn';
  static const _kPrefsSubscriber = 'bdapps.subscriberId';

  Future<SharedPreferences> _ensurePrefs() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  // ---------------------------------------------------------------------------
  // Public API — the only things the app does with bdapps.
  // ---------------------------------------------------------------------------

  /// User-initiated status check. Validates the user's mobile input,
  /// saves it to local cache, and calls
  /// `POST /check_subscription.php`.
  ///
  /// Returns a [SubscriptionVerdict] whose `isRegistered` flag tells
  /// the caller whether to skip the OTP and go straight to `/home`
  /// (`true`) or to push to `/subscription/otp` (`false`).
  Future<SubscriptionVerdict> checkSubscriptionForMobile(
    String rawMobile,
  ) async {
    final cleaned = _sanitizeMsisdn(rawMobile);
    if (cleaned == null) {
      return const SubscriptionVerdict(
        isRegistered: false,
        haveCachedMsisdn: false,
        errorMessage: 'Enter a valid 10- or 11-digit BD mobile number.',
      );
    }
    _phoneNumber = cleaned;
    final prefs = await _ensurePrefs();
    await prefs.setString(_kPrefsPhone, cleaned);
    // Always drop any stale masked subscriberId — the server will
    // return a fresh one if the number is REGISTERED.
    _subscriberId = '';
    await prefs.remove(_kPrefsSubscriber);
    notifyListeners();

    final verdict = await _checkStatusInternal();
    _lastVerdict = verdict;
    return verdict;
  }

  /// Re-check from the dashboard on every launch.
  Future<SubscriptionVerdict> checkStatusFromServer() async {
    final verdict = await _checkStatusInternal();
    _lastVerdict = verdict;
    return verdict;
  }

  /// Cold-launch bootstrap. Called once from the splash screen.
  ///
  /// Returns `true` if we should route the user straight to `/home`
  /// (they were REGISTERED on the server) or `false` if we should
  /// show the mobile-number entry.
  ///
  /// If there's no cached MSISDN/subscriberId (a brand-new install),
  /// this returns `false` immediately WITHOUT a network call — the
  /// splash never blocks on the network on a clean install.
  ///
  /// If the cached state exists, we hit `check_subscription.php`
  /// silently in the background. On REGISTERED we route to home; on
  /// network failure we conservatively treat the cached state as
  /// the truth and send the user to home (they can re-check
  /// later from the dashboard / profile). On UNREGISTERED we wipe
  /// the subscriberId and route to mobile-number.
  Future<bool> bootstrapReturningUser() async {
    // No cached identity → treat as a brand-new install. The mobile
    // number screen is the entry point.
    if (_subscriberId.isEmpty && _phoneNumber.isEmpty) {
      return false;
    }
    try {
      final verdict = await _checkStatusInternal();
      _lastVerdict = verdict;
      if (verdict.isRegistered) {
        return true;
      }
      // Network blip — keep the user on the dashboard so they don't
      // get bounced into the subscribe flow for a transient outage.
      // The dashboard's own re-verify will catch a real cancellation
      // on the next mount.
      if (verdict.hadNetworkError) {
        AppLogger.warn(
          'bdapps bootstrap: network error; treating cached state as '
          'authoritative so the user is not stranded',
        );
        return true;
      }
      // Server says UNREGISTERED — wipe the cached subscriberId so the
      // user is taken through the in-app OTP flow, not just dropped
      // back to mobile entry. The phone is still cached so the field
      // is pre-filled.
      _subscriberId = '';
      final prefs = await _ensurePrefs();
      await prefs.remove(_kPrefsSubscriber);
      return false;
    } catch (e, st) {
      AppLogger.warn('bdapps bootstrap crashed', error: e, stackTrace: st);
      // Same treatment as a network error — never strand the user.
      return true;
    }
  }

  /// One-click unsubscribe. Calls `POST /unsubscribe.php` and on
  /// success clears the local cache + masked subscriberId.
  Future<bool> unsubscribe() async {
    if (_subscriberId.isEmpty && _phoneNumber.isEmpty) {
      return false;
    }
    _setLoading(true);
    try {
      final id = _subscriberId.isNotEmpty ? _subscriberId : _phoneNumber;
      final response = await _service.unsubscribe(subscriberId: id);

      // Server-confirmed cancellation — drop the masked token so any
      // future subscribe attempt must go through the OTP flow again.
      _subscriberId = '';
      final prefs = await _ensurePrefs();
      await prefs.remove(_kPrefsSubscriber);
      await _persistServerStatus(BdSubscriptionStatus.unregistered);
      navigationRequest.value = SubscriptionNavAction.subscriptionRequired;
      AppLogger.info(
        'bdapps unsubscribe → ${response.statusCode} '
        '${response.subscriptionStatus}',
      );
      return true;
    } on BdAppsException catch (e) {
      AppLogger.warn('bdapps unsubscribe failed: $e');
      return false;
    } catch (e, st) {
      AppLogger.error('bdapps unsubscribe crashed', error: e, stackTrace: st);
      return false;
    } finally {
      _setLoading(false);
    }
  }

  /// Wipe in-memory + SharedPreferences bdapps state. Used by the
  /// "Use a different number" affordance on the
  /// subscription-required screen. Does NOT call the server — the
  /// user remains unsubscribed until they re-subscribe.
  Future<void> reset() async {
    _phoneNumber = '';
    _subscriberId = '';
    _serverStatus = BdSubscriptionStatus.unknown;
    _hasEverResolved = true;
    _lastVerdict = null;
    _pendingReferenceNo = null;
    _pendingMobileForOtp = null;
    _lastOtpRequestedAt = null;
    _lastErrorMessage = null;
    _otpRequestJustSucceeded = false;
    try {
      final prefs = await _ensurePrefs();
      await prefs.remove(_kPrefsPhone);
      await prefs.remove(_kPrefsSubscriber);
    } catch (e, st) {
      AppLogger.error(
        'bdapps reset: prefs wipe failed',
        error: e,
        stackTrace: st,
      );
    }
    navigationRequest.value = SubscriptionNavAction.mobileInput;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // In-app OTP flow — talks to /send_otp.php and /verify_otp.php.
  // ---------------------------------------------------------------------------

  /// Send an OTP challenge to the user's mobile number.
  ///
  /// Calls `POST /send_otp.php` with `{ user_mobile }`. On success the
  /// reference number is cached in memory (never persisted) and the
  /// caller can route to `/subscription/otp`.
  ///
  /// Special cases:
  ///   * `E1351` ("user already registered") — treated as success:
  ///     we re-query `check_subscription.php` to confirm the user is
  ///     really subscribed, and flip the local state accordingly. This
  ///     mirrors the website behaviour where a returning subscriber
  ///     never sees an OTP prompt.
  ///   * Network / parse errors — `lastErrorMessage` is populated.
  ///
  /// Returns a [SubscriptionVerdict] whose `isRegistered` flag tells
  /// the caller whether to go to `/home` (`true`) or push to
  /// `/subscription/otp` (`false`).
  Future<SubscriptionVerdict> requestOtp(String rawMobile) async {
    final cleaned = _sanitizeMsisdn(rawMobile);
    if (cleaned == null) {
      final msg = 'Enter a valid 10- or 11-digit BD mobile number.';
      _lastErrorMessage = msg;
      notifyListeners();
      return SubscriptionVerdict(
        isRegistered: false,
        haveCachedMsisdn: false,
        errorMessage: msg,
      );
    }
    _phoneNumber = cleaned;
    _setOtpInFlight(true);
    _lastErrorMessage = null;
    try {
      final response = await _service.requestOtp(subscriberId: cleaned);
      // Persist the mobile immediately so subsequent bootstrap calls
      // (e.g. app re-launch during OTP entry) know which number to
      // re-check against.
      final prefs = await _ensurePrefs();
      await prefs.setString(_kPrefsPhone, cleaned);
      notifyListeners();

      _pendingReferenceNo = response.referenceNo;
      _pendingMobileForOtp = cleaned;
      _lastOtpRequestedAt = DateTime.now();
      _otpRequestJustSucceeded = true;
      notifyListeners();

      AppLogger.info(
        'bdapps requestOtp → ${response.statusCode} '
        'ref=${response.referenceNo ?? "—"}',
      );
      return const SubscriptionVerdict(
        isRegistered: false,
        haveCachedMsisdn: true,
      );
    } on BdAppsException catch (e) {
      if (e.statusCode == BdAppsStatusCodes.otpAlreadyRegistered) {
        // The user is already subscribed. Re-check with the server so
        // the verdict reflects ground truth; this also flips the
        // provider into `registered` and unlocks the dashboard.
        AppLogger.info(
          'bdapps requestOtp → E1351 (already registered); '
          'falling back to check_subscription',
        );
        _lastErrorMessage = null;
        notifyListeners();
        final verdict = await checkSubscriptionForMobile(cleaned);
        return verdict;
      }
      _lastErrorMessage = e.userMessage;
      notifyListeners();
      AppLogger.warn('bdapps requestOtp failed: ${e.userMessage}');
      return SubscriptionVerdict(
        isRegistered: false,
        haveCachedMsisdn: true,
        errorMessage: e.userMessage,
      );
    } catch (e, st) {
      _lastErrorMessage = 'Could not reach the server. Please try again.';
      notifyListeners();
      AppLogger.error('bdapps requestOtp crashed', error: e, stackTrace: st);
      return SubscriptionVerdict(
        isRegistered: false,
        haveCachedMsisdn: true,
        errorMessage: _lastErrorMessage,
        hadNetworkError: true,
      );
    } finally {
      _setOtpInFlight(false);
    }
  }

  /// Verify an OTP the user just typed. Requires that [requestOtp]
  /// was called first (we need the cached `_pendingReferenceNo`).
  ///
  /// Calls `POST /verify_otp.php` with `{ referenceNo, otp }`. Success
  /// rule (mirroring the website):
  ///   * `isSubscribed === true` OR
  ///   * `subscriptionStatus === 'REGISTERED'` OR
  ///   * `subscriptionStatus === 'INITIAL CHARGING PENDING'` OR
  ///   * `statusCode === 'E1351'`
  ///
  /// On success the mobile + masked subscriberId are persisted to
  /// SharedPreferences and the subscription state is flipped to an
  /// active state (REGISTERED or INITIAL CHARGING PENDING —
  /// whichever the server reported).
  Future<SubscriptionVerdict> verifyOtp(String otp) async {
    final referenceNo = _pendingReferenceNo;
    final mobile = _pendingMobileForOtp ?? _phoneNumber;
    if (!_isOtpShape(otp)) {
      final msg = 'Enter the 6-digit code we just sent you.';
      _lastErrorMessage = msg;
      notifyListeners();
      return SubscriptionVerdict(
        isRegistered: false,
        haveCachedMsisdn: mobile.isNotEmpty,
        errorMessage: msg,
      );
    }
    if (referenceNo == null || referenceNo.isEmpty) {
      final msg = 'No OTP request in progress. Please request a new OTP.';
      _lastErrorMessage = msg;
      notifyListeners();
      return SubscriptionVerdict(
        isRegistered: false,
        haveCachedMsisdn: mobile.isNotEmpty,
        errorMessage: msg,
      );
    }
    _setOtpInFlight(true);
    _lastErrorMessage = null;
    try {
      final response = await _service.verifyOtp(
        referenceNo: referenceNo,
        otp: otp,
      );
      final isRegistered =
          response.isSuccess &&
          (response.state.isActive ||
              response.statusCode == BdAppsStatusCodes.otpAlreadyRegistered);

      if (isRegistered) {
        // Persist the mobile + (possibly) the masked subscriberId.
        final prefs = await _ensurePrefs();
        await prefs.setString(_kPrefsPhone, mobile);
        final masked = response.subscriberId;
        if (masked != null && masked.isNotEmpty) {
          _subscriberId = masked;
          await prefs.setString(_kPrefsSubscriber, masked);
        } else if (_subscriberId.isEmpty) {
          // Server didn't return a masked id; derive one so subsequent
          // calls (e.g. /unsubscribe, /check_subscription) have
          // something stable to send.
          _subscriberId = _formatNumericSubscriberId(mobile);
          await prefs.setString(_kPrefsSubscriber, _subscriberId);
        }
        // Clear OTP state.
        _pendingReferenceNo = null;
        _pendingMobileForOtp = null;
        _lastOtpRequestedAt = null;
        _otpRequestJustSucceeded = false;
        // The server-reported state is preserved so the cached
        // serverStatus continues to match what bdapps returned; this
        // also means [isSubscribed] stays true via [isActive] whether
        // the server said REGISTERED or INITIAL CHARGING PENDING.
        final persistedState = response.state.isActive
            ? response.state
            : BdSubscriptionStatus.registered;
        AppLogger.info(
          'bdapps verifyOtp → ${persistedState.name} '
          '(${response.statusCode} ${response.subscriptionStatus})',
        );
        await _persistServerStatus(persistedState);
        notifyListeners();
        return SubscriptionVerdict(isRegistered: true, haveCachedMsisdn: true);
      }
      _lastErrorMessage = BdAppsStatusCodes.describe(
        response.statusCode,
        response.statusDetail,
      );
      notifyListeners();
      AppLogger.warn(
        'bdapps verifyOtp → ${response.statusCode} '
        '${response.statusDetail}',
      );
      return SubscriptionVerdict(
        isRegistered: false,
        haveCachedMsisdn: true,
        errorMessage: _lastErrorMessage,
      );
    } on BdAppsException catch (e) {
      _lastErrorMessage = e.userMessage;
      notifyListeners();
      AppLogger.warn('bdapps verifyOtp failed: ${e.userMessage}');
      return SubscriptionVerdict(
        isRegistered: false,
        haveCachedMsisdn: true,
        errorMessage: e.userMessage,
      );
    } catch (e, st) {
      _lastErrorMessage = 'Could not reach the server. Please try again.';
      notifyListeners();
      AppLogger.error('bdapps verifyOtp crashed', error: e, stackTrace: st);
      return SubscriptionVerdict(
        isRegistered: false,
        haveCachedMsisdn: true,
        errorMessage: _lastErrorMessage,
        hadNetworkError: true,
      );
    } finally {
      _setOtpInFlight(false);
    }
  }

  /// Drop any in-flight OTP challenge state. Called when the user
  /// navigates back from `/subscription/otp` to start over, or when
  /// the app is reset via [reset].
  void clearOtpState() {
    if (_pendingReferenceNo == null &&
        _pendingMobileForOtp == null &&
        _lastOtpRequestedAt == null &&
        _lastErrorMessage == null &&
        !_otpRequestJustSucceeded) {
      return;
    }
    _pendingReferenceNo = null;
    _pendingMobileForOtp = null;
    _lastOtpRequestedAt = null;
    _lastErrorMessage = null;
    _otpRequestJustSucceeded = false;
    notifyListeners();
  }

  void _setOtpInFlight(bool v) {
    if (_otpInFlight == v) return;
    _otpInFlight = v;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Internal — the only place that talks to /check_subscription.php.
  // ---------------------------------------------------------------------------

  Future<SubscriptionVerdict> _checkStatusInternal() async {
    if (_phoneNumber.isEmpty && _subscriberId.isEmpty) {
      return const SubscriptionVerdict(
        isRegistered: false,
        haveCachedMsisdn: false,
      );
    }
    final id = _subscriberId.isNotEmpty ? _subscriberId : _phoneNumber;
    _setLoading(true);
    try {
      final response = await _service.getSubscriptionStatus(subscriberId: id);
      // Treat both `REGISTERED` and `INITIAL CHARGING PENDING` as a
      // valid login state — see [isSubscribed]. Any other status
      // (UNREGISTERED, FAILED, NOT_SUBSCRIBED, …) is not a valid login.
      final registered = response.state.isActive;
      await _persistServerStatus(response.state);
      if (response.state.isActive && _subscriberId.isEmpty) {
        _subscriberId = _formatNumericSubscriberId(_phoneNumber);
        final prefs = await _ensurePrefs();
        await prefs.setString(_kPrefsSubscriber, _subscriberId);
      }
      AppLogger.info(
        'bdapps checkStatus → ${response.statusCode} '
        '${response.subscriptionStatus}',
      );
      return SubscriptionVerdict(
        isRegistered: registered,
        haveCachedMsisdn: true,
      );
    } on BdAppsException catch (e) {
      AppLogger.warn('bdapps checkStatus failed: ${e.userMessage}');
      return SubscriptionVerdict(
        isRegistered: false,
        haveCachedMsisdn: true,
        errorMessage: e.userMessage,
        hadNetworkError: e.kind == BdAppsErrorKind.http,
      );
    } catch (e, st) {
      AppLogger.error('bdapps checkStatus crashed', error: e, stackTrace: st);
      return SubscriptionVerdict(
        isRegistered: false,
        haveCachedMsisdn: true,
        errorMessage: 'Could not reach the server. Please try again.',
        hadNetworkError: true,
      );
    } finally {
      _setLoading(false);
    }
  }

  Future<void> _persistServerStatus(BdSubscriptionStatus state) async {
    final changed = _serverStatus != state;
    _serverStatus = state;
    if (changed) notifyListeners();
    // PRD-2026-07-18 device-based profile — mirror the bdapps
    // verdict onto the user's `users/{phone}` doc so the profile /
    // leaderboard / category progress stay attached to the same
    // phone-keyed identity. Failure here is non-fatal (the in-memory
    // state is the source of truth for the route gate).
    final firestore = _firestoreService;
    final phone = _phoneNumber.trim();
    if (firestore != null && phone.isNotEmpty) {
      final subscriberIdForMirror = _subscriberId.isEmpty
          ? _formatNumericSubscriberId(phone)
          : _subscriberId;
      try {
        await firestore.updateUserSubscriptionFields(
          uid: phone,
          phoneNumber: phone,
          subscriberId: subscriberIdForMirror,
          subscriptionStatus: _statusForMirror(state),
        );
      } catch (e, st) {
        AppLogger.warn(
          'subscriptionProvider: mirror to Firestore failed',
          error: e,
          stackTrace: st,
        );
      }
    }
  }

  String _statusForMirror(BdSubscriptionStatus state) {
    switch (state) {
      case BdSubscriptionStatus.registered:
        return 'REGISTERED';
      case BdSubscriptionStatus.initialChargingPending:
        return 'INITIAL CHARGING PENDING';
      case BdSubscriptionStatus.unregistered:
        return 'UNREGISTERED';
      case BdSubscriptionStatus.unknown:
        return 'UNKNOWN';
    }
  }

  /// Build `tel:8801XXXXXXXXX` from the cached local phone number.
  String _formatNumericSubscriberId(String local) {
    final e164 = phone.normalizeTo880(local);
    if (e164 != null) return 'tel:$e164';
    // Fallback: best-effort digits only — never throw.
    final digits = local.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.isEmpty ? '' : 'tel:$digits';
  }

  void _setLoading(bool v) {
    if (_isLoading == v) return;
    _isLoading = v;
    notifyListeners();
  }

  /// Strip a Bangladeshi mobile number down to the canonical `01X…` form.
  /// Accepts `+880…`, `880…`, `01…`, or `1…` inputs. The PHP backend
  /// receives the canonical `01XXXXXXXXX` form.
  String? _sanitizeMsisdn(String input) {
    return phone.normalizeToLocal01(input);
  }

  /// True when [otp] is exactly six ASCII digits. Pure and bounds-safe —
  /// uses `codeUnits` so an empty string or an arbitrary surrogate pair
  /// never trips a `RangeError`.
  static bool _isOtpShape(String otp) {
    if (otp.length != 6) return false;
    for (final c in otp.codeUnits) {
      if (c < 0x30 || c > 0x39) return false;
    }
    return true;
  }
}

/// Outcome of a server status check. Returned by the provider's
/// status methods so the calling page can decide where to navigate.
class SubscriptionVerdict {
  const SubscriptionVerdict({
    required this.isRegistered,
    required this.haveCachedMsisdn,
    this.errorMessage,
    this.hadNetworkError = false,
  });

  final bool isRegistered;
  final bool haveCachedMsisdn;
  final String? errorMessage;

  /// True when the check failed because the network was unreachable
  /// (as opposed to the server actively saying UNREGISTERED). Pages
  /// can use this to decide between a transient-error toast and a
  /// "subscription required" screen.
  final bool hadNetworkError;
}

/// One-shot navigation intents the provider raises when it wants the
/// UI to navigate. The companion widgets
/// `addListener` on [SubscriptionProvider.navigationRequest].
enum SubscriptionNavAction { none, home, subscriptionRequired, mobileInput }

// Expose the bdapps config so callers can render a "not configured"
// screen if the build is missing the dart-define.
extension SubscriptionProviderConfig on SubscriptionProvider {
  bool get isBackendConfigured => BdAppsConfig.instance.isConfigured;
}
