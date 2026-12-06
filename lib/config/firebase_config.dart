import 'package:firebase_core/firebase_core.dart';

/// Environments supported by Time Logger.
enum AppEnvironment { dev, prod }

/// Put your Firebase Web/Android keys here (from Firebase Console -> Project Settings)
/// OR run `flutterfire configure` in the project root to generate `firebase_options.dart`.
///
/// Until you fill in these values, the app works 100% offline using local storage
/// and queues logs so they can sync to Cloud Firestore later.
class FirebaseConfig {
  // ---------------------------------------------------------------------------
  // 1. DEVELOPMENT PROJECT KEYS (e.g., time-logger-dev)
  // ---------------------------------------------------------------------------
  static const String devWebClientId = 'YOUR_DEV_WEB_CLIENT_ID';
  static const FirebaseOptions devOptions = FirebaseOptions(
    apiKey: 'YOUR_DEV_API_KEY',
    appId: 'YOUR_DEV_APP_ID',
    messagingSenderId: 'YOUR_DEV_SENDER_ID',
    projectId: 'YOUR_DEV_PROJECT_ID',
    storageBucket: 'YOUR_DEV_PROJECT_ID.appspot.com',
  );

  // ---------------------------------------------------------------------------
  // 2. PRODUCTION PROJECT KEYS (e.g., time-logger-prod)
  // ---------------------------------------------------------------------------
  static const String prodWebClientId = 'YOUR_PROD_WEB_CLIENT_ID';
  static const FirebaseOptions prodOptions = FirebaseOptions(
    apiKey: 'YOUR_PROD_API_KEY',
    appId: 'YOUR_PROD_APP_ID',
    messagingSenderId: 'YOUR_PROD_SENDER_ID',
    projectId: 'YOUR_PROD_PROJECT_ID',
    storageBucket: 'YOUR_PROD_PROJECT_ID.appspot.com',
  );

  static String? webClientIdFor(AppEnvironment env) {
    final id = env == AppEnvironment.dev ? devWebClientId : prodWebClientId;
    return id.startsWith('YOUR_') ? null : id;
  }

  static FirebaseOptions optionsFor(AppEnvironment env) {
    return env == AppEnvironment.dev ? devOptions : prodOptions;
  }

  static bool isConfigured(AppEnvironment env) {
    final opts = optionsFor(env);
    return !opts.apiKey.startsWith('YOUR_') &&
        !opts.projectId.startsWith('YOUR_') &&
        !opts.appId.startsWith('YOUR_');
  }
}
