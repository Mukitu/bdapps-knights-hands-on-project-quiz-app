import 'package:flutter/foundation.dart' show ValueNotifier, Listenable;
import 'package:go_router/go_router.dart';

import 'models/question.dart';
import 'models/quiz_result.dart';
import 'pages/ai_page.dart';
import 'pages/home_page.dart';
import 'pages/otp_verify_page.dart';
import 'pages/profile_page.dart';
import 'pages/public_result_page.dart';
import 'pages/quiz_loading_page.dart';
import 'pages/quiz_management_page.dart';
import 'pages/quiz_question_page.dart';
import 'pages/result_page.dart';
import 'pages/scoreboard_page.dart';
import 'pages/splash_page.dart';
import 'pages/subscription_landing_page.dart';

import 'providers/subscription_provider.dart';

/// Application router — mobile-only subscription flow.
///
/// # Routes
///
///   `/splash`                    brand splash; auto-routes to
///                                `/subscription` after ~1.5s. Does
///                                NOT make any network calls.
///   `/subscription`              mobile-number entry. The first
///                                interactive screen the user sees
///                                after the splash. Tapping "Continue"
///                                triggers the only bootstrap network
///                                call (`check_subscription.php`).
///                                Registered users land directly on
///                                `/home`; unregistered users
///                                auto-receive an OTP and push to
///                                `/subscription/otp`.
///   `/subscription/otp`          OTP entry screen. Reachable only
///                                after `requestOtp` succeeded.
///   `/subscription-required`     legacy URL kept as a deep-link
///                                compat redirect to `/subscription`.
///   `/home`                      main app shell (categories + tabs)
///   `/quiz-loading`              pre-quiz loading screen
///   `/quiz-question`             in-quiz
///   `/quiz-management`           result / scoreboard / share
///   `/quiz-result`               result detail
///   `/scoreboard`                global leaderboard
///   `/profile`                   user profile (XP, accuracy, etc.)
///   `/ai-interaction`            AI chat
///   `/result/:id`                public shareable result page
///
/// # Source of truth
///
/// `SubscriptionProvider.isSubscribed` is the only gate. The splash
/// never blocks on the network; the user's first interactive action
/// (tapping Continue on `/subscription`) is what triggers the
/// bootstrap network call.
class AppRoute {
  AppRoute._();

  static const String splash = '/';
  static const String subscription = '/subscription';
  static const String subscriptionOtp = '/subscription/otp';
  static const String subscriptionRequired = '/subscription-required';
  static const String home = '/home';
  static const String quizQuestion = '/quiz-question';
  static const String quizLoading = '/quiz-loading';
  static const String quizManagement = '/quiz-management';
  static const String quizResult = '/quiz-result';
  static const String scoreboard = '/scoreboard';
  static const String profile = '/profile';
  static const String ai = '/ai-interaction';
  static const String publicResult = '/result/:id';

  /// Reference to the SubscriptionProvider used by the router. Set
  /// from `main.dart` before `runApp()`. Read by `redirect` to enforce
  /// the premium gate. May be `null` in unit tests.
  static SubscriptionProvider? _boundSubscriptionProvider;

  /// Notifier fed by SubscriptionProvider's `addListener`. We piggy-
  /// back on this rather than reading the provider directly inside the
  /// static `routes` initializer (which has no `BuildContext`).
  static final ValueNotifier<int> _subscriptionRefresh = ValueNotifier<int>(0);

  /// Bind the live SubscriptionProvider to the static router. Call
  /// from `main.dart` immediately after constructing the provider.
  static void bindSubscriptionProvider(SubscriptionProvider p) {
    _boundSubscriptionProvider = p;
    p.addListener(_onProviderChanged);
  }

  static void _onProviderChanged() {
    _subscriptionRefresh.value = (_subscriptionRefresh.value + 1) & 0x7fffffff;
  }

  static SubscriptionProvider? get _subProviderMaybe =>
      _boundSubscriptionProvider;

  /// Minimal redirect-loop guard: count recent redirects per
  /// (from, to) pair. When the count exceeds [_maxRedirectsInWindow]
  /// we stop redirecting so the user is never bounced forever.
  static const int _maxRedirectsInWindow = 4;
  static const Duration _redirectWindow = Duration(seconds: 3);
  static final List<({String from, String to, DateTime at})> _redirectLog =
      <({String from, String to, DateTime at})>[];

  static bool _wouldLoop(String from, String to) {
    final now = DateTime.now();
    _redirectLog.removeWhere(
      (entry) => now.difference(entry.at) > _redirectWindow,
    );
    final recent = _redirectLog
        .where((e) => e.from == from && e.to == to)
        .length;
    if (recent >= _maxRedirectsInWindow) return true;
    _redirectLog.add((from: from, to: to, at: now));
    return false;
  }

  static final routes = GoRouter(
    initialLocation: splash,
    debugLogDiagnostics: false,
    refreshListenable: Listenable.merge([_subscriptionRefresh]),
    redirect: (context, state) {
      final sub = _subProviderMaybe;
      final loc = state.matchedLocation;

      // Public result route is accessible without a subscription.
      if (loc.startsWith('/result/')) return null;

      // Subscription surface routes are always allowed regardless of
      // the user's current state — the user MUST be able to enter a
      // mobile number even if no subscription has been confirmed yet.
      final isSubscriptionSurface =
          loc == subscription ||
          loc == subscriptionOtp ||
          loc.startsWith('$subscriptionOtp/');
      if (isSubscriptionSurface) {
        // If the user is already REGISTERED, push them straight into
        // the app — there is nothing for them on the subscribe flow.
        if (sub != null && sub.isSubscribed) {
          if (_wouldLoop(loc, home)) return null;
          return home;
        }
        // /subscription/otp requires a live reference number. If
        // there isn't one (e.g. the user cold-linked into the route
        // without first tapping "Continue"), bounce back to the
        // landing page.
        if (loc == subscriptionOtp &&
            (sub == null || sub.pendingReferenceNo == null)) {
          if (_wouldLoop(loc, subscription)) return null;
          return subscription;
        }
        return null;
      }

      // Legacy /subscription-required URL: bounce to the new in-app
      // surface so any old deep links keep working.
      if (loc == subscriptionRequired) {
        if (_wouldLoop(loc, subscription)) return null;
        return subscription;
      }

      // Subscription gate: any private route accessed without an
      // active bdapps subscription is bounced to `/subscription`
      // (which is the in-app mobile-number entry that kicks off the
      // check_subscription flow).
      const privatePrefixes = [
        '/home',
        '/quiz-',
        '/scoreboard',
        '/profile',
        '/ai-interaction',
      ];
      final isPrivate = privatePrefixes.any((p) => loc.startsWith(p));
      if (isPrivate) {
        if (sub == null || !sub.isSubscribed) {
          if (_wouldLoop(loc, subscription)) return null;
          return subscription;
        }
      }

      // Already on a public surface — no further redirects.
      return null;
    },
    routes: [
      GoRoute(path: splash, builder: (context, state) => const SplashPage()),
      GoRoute(
        path: subscription,
        builder: (context, state) => const SubscriptionLandingPage(),
        routes: [
          GoRoute(
            path: 'otp',
            builder: (context, state) => const OtpVerifyPage(),
          ),
        ],
      ),
      // Legacy alias for deep links — redirect logic above routes
      // /subscription-required → /subscription before this builds.
      GoRoute(path: subscriptionRequired, redirect: (_, _) => subscription),
      GoRoute(path: home, builder: (context, state) => const HomePage()),
      GoRoute(
        path: quizQuestion,
        builder: (context, state) =>
            QuizQuestionPage(questions: state.extra as List<Question>),
      ),
      GoRoute(
        path: quizLoading,
        builder: (context, state) => const QuizLoadingPage(),
      ),
      GoRoute(
        path: quizManagement,
        builder: (context, state) => const QuizManagementPage(),
      ),
      GoRoute(
        path: quizResult,
        builder: (context, state) {
          final result = state.extra as QuizResult;
          return ResultPage(result: result);
        },
      ),
      GoRoute(
        path: scoreboard,
        builder: (context, state) => const ScoreboardPage(),
      ),
      GoRoute(path: profile, builder: (context, state) => const ProfilePage()),
      GoRoute(path: ai, builder: (context, state) => const AiPage()),
      GoRoute(
        path: publicResult,
        builder: (context, state) {
          final id = state.pathParameters['id'] ?? '';
          return PublicResultPage(quizRunId: id);
        },
      ),
    ],
  );
}
