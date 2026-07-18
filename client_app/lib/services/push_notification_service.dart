import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:quiz_app/app_route.dart';
import 'package:quiz_app/utils/logger.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Background handler runs in a separate isolate; AppLogger routes through
  // `dart:developer` which is reachable there too. Avoid `debugPrint` here
  // so a production APK does not leak the FCM payload to logcat.
  AppLogger.debug('FCM background: ${message.messageId}');
}

class PushNotificationService {
  // Singleton pattern
  static final PushNotificationService _instance =
      PushNotificationService._internal();

  factory PushNotificationService() {
    return _instance;
  }

  PushNotificationService._internal();

  final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  Future<void> _initLocalNotifications() async {
    if (kIsWeb) {
      // Local notifications are not supported on web. Skip silently.
      AppLogger.debug(
        'PushNotificationService: Skipping local notifications on Web',
      );
      return;
    }

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings initializationSettingsDarwin =
        DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        );

    const InitializationSettings initializationSettings =
        InitializationSettings(
          android: initializationSettingsAndroid,
          iOS: initializationSettingsDarwin,
        );

    await _localNotificationsPlugin.initialize(
      settings: initializationSettings,
    );
  }

  Future<void> initialize() async {
    // PushNotificationService is disabled on Web because:
    //   1. Firebase Messaging on Web requires a valid `firebase-messaging-sw.js`
    //      service worker that is served with `text/javascript` MIME type.
    //      Without it, the browser logs a "failed-service-worker-registration"
    //      error and the app can render a white screen.
    //   2. Flutter local notifications are not supported on Web.
    // We therefore guard ALL Firebase Messaging logic behind `kIsWeb`.
    if (kIsWeb) {
      AppLogger.debug(
        'PushNotificationService: Disabled on Web (Messaging not initialized).',
      );
      return;
    }

    // Request permission from the user
    NotificationSettings settings = await _firebaseMessaging.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );

    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      AppLogger.info('PushNotificationService: User granted permission');
      // Get the FCM device token
      String? token = await _firebaseMessaging.getToken();
      AppLogger.debug('PushNotificationService FCM Token: $token');
    } else if (settings.authorizationStatus ==
        AuthorizationStatus.provisional) {
      AppLogger.info(
        'PushNotificationService: User granted provisional permission',
      );
    } else {
      AppLogger.warn(
        'PushNotificationService: User declined or has not accepted permission',
      );
    }

    // Set background message handler
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    // Initialize flutter local notifications
    await _initLocalNotifications();

    // Listen to foreground messages
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      AppLogger.debug('FCM foreground: ${message.messageId}');

      RemoteNotification? notification = message.notification;
      AndroidNotification? android = message.notification?.android;

      if (notification != null && android != null) {
        _localNotificationsPlugin.show(
          id: notification.hashCode,
          title: notification.title,
          body: notification.body,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'high_importance_channel',
              'High Importance Notifications',
              channelDescription:
                  'This channel is used for important notifications.',
              importance: Importance.max,
              priority: Priority.high,
              icon: '@mipmap/ic_launcher',
            ),
          ),
        );
      }
    });

    // Setup handling for interacted messages (tapped notifications)
    await _setupInteractedMessage();
  }

  Future<void> _setupInteractedMessage() async {
    // 1. Terminated state
    // Get any messages which caused the application to open from
    // a terminated state.
    RemoteMessage? initialMessage = await FirebaseMessaging.instance
        .getInitialMessage();

    if (initialMessage != null) {
      _handleMessage(initialMessage, isInitial: true);
    }

    // 2. Background state
    // Handle any interaction when the app is in the background via a
    // Stream listener
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      _handleMessage(message, isInitial: false);
    });
  }

  void _handleMessage(RemoteMessage message, {bool isInitial = false}) {
    AppLogger.debug(
      'PushNotificationService: Handling interacted message: ${message.messageId}',
    );

    try {
      final data = message.data;
      // Safely extract the target path
      if (data.containsKey('path')) {
        final path = data['path'];
        if (path != null && path is String && path.isNotEmpty) {
          if (isInitial) {
            // Delay navigation for terminated state to allow go_router to fully mount
            // and auth state to resolve before pushing the route.
            Future.delayed(const Duration(milliseconds: 1000), () {
              AppRoute.routes.push(path);
            });
          } else {
            // App is already running in background, safe to push immediately
            AppRoute.routes.push(path);
          }
        }
      }
    } catch (e, st) {
      AppLogger.error(
        'PushNotificationService: route parse failed',
        error: e,
        stackTrace: st,
      );
    }
  }
}
