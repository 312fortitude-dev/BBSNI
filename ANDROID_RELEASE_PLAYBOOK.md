# Android release playbook

## Working configuration

- Package name: `com.bbsni.challenge`
- Release signing: `android/key.properties` with `bbsni-upload-key.jks`
- Keep both files private and backed up. They are excluded by `.gitignore`.
- Increment the number after `+` in `pubspec.yaml` for every Play upload.
- Build 7 was the first confirmed build that opened after the startup fixes.
- Do not retry generated plugin registration from `onPostResume`. Builds 9 and
  10 carried that experiment and could crash while Android resumed the app.

## Startup failure we fixed

The Play build initially stayed on the splash screen and reported:

```text
PlatformException(channel-error, unable to establish connection on channel:
dev.flutter.pigeon.shared_preferences_android.SharedPreferencesApi.getAll)
```

Supabase Flutter uses `shared_preferences` by default to restore the saved login
session. The Android Pigeon channel was unavailable during startup, so Supabase
failed before it could connect.

The working solution was:

1. Register plugins independently in `MainActivity.kt` using `safeRegister`.
   The generated all-or-nothing path could stop after a legacy JVM `Error`.
2. Keep legacy Health last so it cannot block Image Picker, WebView, shared
   preferences, notifications, or URL Launcher.
3. Add the app-owned `bbsni/native_storage` method channel in `MainActivity.kt`.
4. Use `NativeAuthLocalStorage` and `NativePkceStorage` for Supabase on Android.
5. Continue using Supabase's normal storage implementation on iOS and web.
6. Initialize notifications after `runApp`, because notifications are optional
   and must never prevent the first screen from appearing.
7. Add startup timeouts and always clear loading indicators in `finally`.

Do not call `GeneratedPluginRegistrant.registerWith` manually or retry plugin
registration from `onPostResume`.

### Plugin isolation added in build 13

Android showed `MissingPluginException` for Health and Pigeon channel errors
for Image Picker, while WebView-backed mobility video was unresponsive. This
meant generated registration stopped before reaching those plugins. Build 13
registers each Android plugin independently and catches `Throwable`, not only
`Exception`. Health is registered last, so a Health Connect startup failure
cannot prevent photos, preferences, links, notifications, or WebView from
working.

## Android build compatibility

Step sync uses `health` 13.3.1 or newer with Android Health Connect. It requires
Android 8.0 (API 26) or newer. Do not restore the legacy Google Fit package or
its old `third_party` overrides.

`android/gradle.properties` includes:

```properties
kotlin.compiler.execution.strategy=in-process
```

This avoids Kotlin daemon permission failures on this Mac.

## Release build steps

From the Flutter project folder:

```bash
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
export PATH="$JAVA_HOME/bin:$PATH"

flutter pub get
flutter analyze --no-pub
flutter test --no-pub
flutter build appbundle --release --no-pub
```

Upload this file to Google Play:

```text
build/app/outputs/bundle/release/app-release.aab
```

## Before releasing

1. Confirm the Play Console version code matches the new build number.
2. Run all required Supabase migrations before testers open the update.
3. Test login using a normal approved Supabase member.
4. Test a clean install and an update from the previous Play build.
5. Test photo uploads, mobility playback, steps, notifications, and chat.
6. Keep the previous working internal-testing release available until the new
   release is confirmed.

## If startup fails again

Check **Google Play Console > Quality > Android vitals > Crashes and ANRs** or
connect a phone with USB debugging and capture `adb logcat`. Do not repeatedly
clean and rebuild without reading the native crash trace first.
