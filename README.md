# Time Logger

Fast, low-friction Android event logger built with Flutter + Firebase Cloud Firestore. Designed to log timestamped events (with outcome `+1 / 0 / -1` and category) from:

- **In-app 10-second capture**
- **Lock screen & notification shade** (inline reply on `+ Good`, `0 Neutral`, `- Bad`)
- **Home-screen widget** (1-tap outcome buttons + Quick Note)

## Latest APK Download

- **GitHub Releases (Latest):** `https://github.com/iravishankarpal/time-logger/releases/latest`

## Firebase Setup

1. Open `lib/config/firebase_config.dart` and add your `devOptions` and `prodOptions` keys from Firebase Console, **or** run:
   ```bash
   flutterfire configure
   ```
2. Until Firebase keys are added, all logs are saved locally on-device and queued to sync automatically once configured.



