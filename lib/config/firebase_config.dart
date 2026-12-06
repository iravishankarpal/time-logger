import 'package:firebase_core/firebase_core.dart';

import '../firebase_options.dart';

/// Single production Firebase configuration for Time Logger (`time-logger-be029`).
class FirebaseConfig {
  static const String webClientId =
      '39708056516-d7opubc1b27fq48tj3pandfpfo2kmdpl.apps.googleusercontent.com';

  static FirebaseOptions get options => DefaultFirebaseOptions.currentPlatform;

  static bool get isConfigured {
    final opts = options;
    return !opts.apiKey.startsWith('YOUR_') &&
        !opts.projectId.startsWith('YOUR_') &&
        !opts.appId.startsWith('YOUR_');
  }
}
