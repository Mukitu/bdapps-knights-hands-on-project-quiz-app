import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';
import 'dart:async' show unawaited;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:quiz_app/firebase_options.dart';
import 'package:quiz_app/models/scoreboard_entry.dart';
import 'package:quiz_app/providers/profile_provider.dart';
import 'package:quiz_app/providers/scoreboard_provider.dart';
import 'package:quiz_app/providers/subscription_provider.dart';

import 'package:quiz_app/repository/profile_repository.dart';
import 'package:quiz_app/repository/scoreboard_repository.dart';
import 'package:quiz_app/repository/quiz_repository.dart';
import 'package:quiz_app/repository/ai_repository.dart';
import 'package:quiz_app/services/firestore_service.dart';
import 'package:quiz_app/services/hive_storage_service.dart';
import 'package:quiz_app/services/api_client.dart';
import 'package:quiz_app/services/ai_service.dart';
import 'package:quiz_app/services/push_notification_service.dart';

import 'package:quiz_app/utils/logger.dart';

import 'package:quiz_app/utils/device_identity.dart';
import 'package:quiz_app/utils/theme/app_theme.dart';

import 'app_route.dart';
import 'providers/quiz_provider.dart';
import 'providers/ai_provider.dart';

void main() async {
  // Surface the full Flutter stack to the device log so the real
  // exception (file / class / line) is visible. We deliberately do
  // NOT replace the framework's default error UI with a branded
  // "App failed to start" page — that path swallowed the original
  // RangeError and made debugging impossible.
  FlutterError.onError = (details) {
    AppLogger.error(
      'FlutterError: ${details.exceptionAsString()}',
      error: details.exception,
      stackTrace: details.stack,
    );
    FlutterError.presentError(details);
  };
  await _bootstrap();
}

Future<void> _bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase is required for production mobile builds. On web or
  // when --dart-define flags are missing we tolerate the failure so
  // the rest of the UI still mounts. The flag `FirestoreService.
  // firebaseReady` signals whether downstream code should attempt
  // network reads/writes against Firestore.
  if (!kIsWeb) {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      FirestoreService.markFirebaseReady();
    } catch (e, st) {
      AppLogger.warn(
        'main: Firebase init failed (continuing without it)',
        error: e,
        stackTrace: st,
      );
    }
  }

  // Optional services — failures here must not strand the app shell.
  await _safeStep('Hive.initFlutter', () async {
    await Hive.initFlutter();
    Hive.registerAdapter(ScoreboardEntryAdapter());
  });

  await _safeStep('DeviceIdentity.getOrCreate', () async {
    await DeviceIdentity.getOrCreate();
  });

  SharedPreferences sharedPrefs;
  try {
    sharedPrefs = await SharedPreferences.getInstance();
  } catch (e, st) {
    AppLogger.warn(
      'main: SharedPreferences.getInstance failed; re-trying empty',
      error: e,
      stackTrace: st,
    );
    // Surface the real failure to the Flutter framework — it will
    // render the standard error widget with the real stack. We do
    // NOT mask it with a fake success path.
    rethrow;
  }

  final firestoreService = FirestoreService();
  final hiveStorageService = HiveStorageService();
  final apiClient = ApiClient();
  final aiService = AiService();

  if (!kIsWeb) {
    unawaited(_safePushInit());
  }

  final profileRepository = ProfileRepository(
    firestoreService: firestoreService,
  );
  final scoreboardRepository = ScoreboardRepository(
    firestoreService: firestoreService,
    hiveStorageService: hiveStorageService,
  );
  final quizRepository = QuizRepository(
    apiClient: apiClient,
    aiService: aiService,
  );
  final aiRepository = AiRepository(aiService: aiService);

  final subscriptionProvider = SubscriptionProvider(
    prefs: sharedPrefs,
    firestoreService: firestoreService,
  );
  AppRoute.bindSubscriptionProvider(subscriptionProvider);

  PaintingBinding.instance.imageCache.maximumSize = 200;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 50 << 20;

  runApp(
    QuizApp(
      profileRepository: profileRepository,
      scoreboardRepository: scoreboardRepository,
      quizRepository: quizRepository,
      aiRepository: aiRepository,
      subscriptionProvider: subscriptionProvider,
    ),
  );
}

/// Optional bootstrap step. Failures here are logged with the full
/// stack so the underlying cause remains visible — they never block
/// the app shell.
Future<void> _safeStep(String label, Future<void> Function() body) async {
  try {
    await body();
  } catch (e, st) {
    AppLogger.error(
      'main: bootstrap step "$label" failed',
      error: e,
      stackTrace: st,
    );
  }
}

Future<void> _safePushInit() async {
  try {
    final pushNotificationService = PushNotificationService();
    await pushNotificationService.initialize();
  } catch (e, st) {
    AppLogger.warn(
      'main: PushNotificationService.initialize failed',
      error: e,
      stackTrace: st,
    );
  }
}

class QuizApp extends StatelessWidget {
  final ProfileRepository profileRepository;
  final ScoreboardRepository scoreboardRepository;
  final QuizRepository quizRepository;
  final AiRepository aiRepository;
  final SubscriptionProvider subscriptionProvider;

  const QuizApp({
    super.key,
    required this.profileRepository,
    required this.scoreboardRepository,
    required this.quizRepository,
    required this.aiRepository,
    required this.subscriptionProvider,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SubscriptionProvider>.value(
          value: subscriptionProvider,
        ),
        ChangeNotifierProvider(
          create: (_) => QuizProvider(repository: quizRepository),
        ),
        ChangeNotifierProvider(
          create: (_) => ScoreboardProvider(repository: scoreboardRepository),
        ),
        ChangeNotifierProvider(
          create: (_) => ProfileProvider(profileRepository: profileRepository),
        ),
        ChangeNotifierProvider(
          create: (_) => AiProvider(aiRepository: aiRepository),
        ),
      ],
      child: MaterialApp.router(
        title: 'Quiz App BD',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: ThemeMode.light,
        routerConfig: AppRoute.routes,
        builder: (context, child) {
          return child ?? const SizedBox.shrink();
        },
      ),
    );
  }
}
