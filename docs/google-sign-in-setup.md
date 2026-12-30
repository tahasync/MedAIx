# Google Sign-In setup

Android Google Sign-In checks the installed app's signing certificate against
the Android OAuth clients registered for the Firebase project. The local debug
APK currently uses this SHA-1:

```text
62:18:5E:55:7C:6C:92:1C:83:AD:BA:59:60:A4:85:23:05:66:76:67
```

The Firebase Android app now has this debug fingerprint registered, and the
local `google-services.json` was refreshed from Firebase to include it. Before
that update, neither existing Android OAuth fingerprint matched the local
debug certificate, so Google sign-in failed even though Firebase
initialization succeeded.

## Update the debug configuration

1. In Firebase Console, open project `tahasyncmedaix` and select the Android
   app with package name `com.tahasync.medaix`.
2. Add the debug SHA-1 above to the app's certificate fingerprints and save.
3. Download the refreshed `google-services.json` and replace
   `app/android/app/google-services.json`.
4. Rebuild and install with `flutter build apk --debug`, then test a fresh
   Google sign-in.

The app's Gradle Google Services plugin supplies the web OAuth client ID from
`google-services.json`; the Dart code does not need a hard-coded client ID.

## Release builds

GitHub Actions supplies Firebase configuration through the
`FIREBASE_ANDROID_CONFIG_JSON` secret. Refresh that secret with the updated
Firebase JSON when the registered release signing fingerprint changes. Keep
the release keystore and its passwords in their existing signing secrets.

To check another local machine's debug certificate, run
`cd app/android; .\\gradlew signingReport` and register the SHA-1 reported for
the `debug` variant.
