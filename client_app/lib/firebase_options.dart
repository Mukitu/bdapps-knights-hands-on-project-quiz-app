// Firebase configuration — populated at build time via --dart-define.
//
// All keys are read from compile-time environment variables so no real
// production credentials live in the source repository. The FlutterFire
// CLI (`flutterfire configure`) can still generate a populated version of
// this file locally, but the values shown here are only placeholders.
//
// Build invocation:
//
//     flutter build apk \
//       --dart-define=FIREBASE_WEB_API_KEY=AIza... \
//       --dart-define=FIREBASE_WEB_APP_ID=1:...:web:... \
//       --dart-define=FIREBASE_WEB_PROJECT_ID=your_project \
//       --dart-define=FIREBASE_WEB_AUTH_DOMAIN=your_project.firebaseapp.com \
//       --dart-define=FIREBASE_WEB_STORAGE_BUCKET=your_project.appspot.com \
//       --dart-define=FIREBASE_WEB_MESSAGING_SENDER_ID=... \
//       --dart-define=FIREBASE_WEB_MEASUREMENT_ID=G-... \
//       --dart-define=FIREBASE_ANDROID_API_KEY=AIza... \
//       --dart-define=FIREBASE_ANDROID_APP_ID=1:...:android:... \
//       --dart-define=FIREBASE_ANDROID_MESSAGING_SENDER_ID=... \
//       --dart-define=FIREBASE_ANDROID_PROJECT_ID=... \
//       --dart-define=FIREBASE_ANDROID_STORAGE_BUCKET=...
//
// iOS keys have the same `--dart-define=FIREBASE_IOS_*` shape.
//
// If you forget to pass a flag, the Firebase SDK throws a friendly
// `FirebaseException` during init rather than silently falling back to
// garbage credentials.

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return _unsupported('macos');
      case TargetPlatform.windows:
        return _unsupported('windows');
      case TargetPlatform.linux:
        return _unsupported('linux');
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static FirebaseOptions _unsupported(String platform) {
    throw UnsupportedError(
      'DefaultFirebaseOptions have not been configured for $platform - '
      're-run `flutterfire configure` or supply --dart-define flags.',
    );
  }

  /// Web Firebase options. All fields come from --dart-define so the repo
  /// contains zero secret credentials.
  static const FirebaseOptions web = FirebaseOptions(
    apiKey: String.fromEnvironment('FIREBASE_WEB_API_KEY'),
    appId: String.fromEnvironment('FIREBASE_WEB_APP_ID'),
    messagingSenderId: String.fromEnvironment(
      'FIREBASE_WEB_MESSAGING_SENDER_ID',
    ),
    projectId: String.fromEnvironment('FIREBASE_WEB_PROJECT_ID'),
    authDomain: String.fromEnvironment('FIREBASE_WEB_AUTH_DOMAIN'),
    storageBucket: String.fromEnvironment('FIREBASE_WEB_STORAGE_BUCKET'),
    measurementId: String.fromEnvironment('FIREBASE_WEB_MEASUREMENT_ID'),
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: String.fromEnvironment('FIREBASE_ANDROID_API_KEY'),
    appId: String.fromEnvironment('FIREBASE_ANDROID_APP_ID'),
    messagingSenderId: String.fromEnvironment(
      'FIREBASE_ANDROID_MESSAGING_SENDER_ID',
    ),
    projectId: String.fromEnvironment('FIREBASE_ANDROID_PROJECT_ID'),
    storageBucket: String.fromEnvironment('FIREBASE_ANDROID_STORAGE_BUCKET'),
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: String.fromEnvironment('FIREBASE_IOS_API_KEY'),
    appId: String.fromEnvironment('FIREBASE_IOS_APP_ID'),
    messagingSenderId: String.fromEnvironment(
      'FIREBASE_IOS_MESSAGING_SENDER_ID',
    ),
    projectId: String.fromEnvironment('FIREBASE_IOS_PROJECT_ID'),
    storageBucket: String.fromEnvironment('FIREBASE_IOS_STORAGE_BUCKET'),
    androidClientId: String.fromEnvironment('FIREBASE_IOS_ANDROID_CLIENT_ID'),
    iosClientId: String.fromEnvironment('FIREBASE_IOS_CLIENT_ID'),
    iosBundleId: 'com.quizApp',
  );
}
