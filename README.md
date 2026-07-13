# BBSNI Flutter

Native Flutter conversion of the BBSNI 312 Fortitude Challenge web app.

## What is included

- Supabase login, signup, password reset, and approval-pending screen.
- My Day dashboard with challenge progress, daily dose, stats, day switching, daily checklist, proof-photo upload, and water tracker.
- Squad page with today's board, penalty board, and punishment fund.
- Weekly challenge page with logging, proof upload, macro targets, tips, and leaderboard.
- Feed page with filters, posting, photo uploads, recipe links, reactions, comments, and load more.
- Android, iOS, and web project scaffolding.

## Run

```sh
flutter pub get
flutter run
```

## Build checks run

```sh
flutter analyze
flutter build web
```

Both passed. `flutter build apk --debug` could not complete on this machine because no Android SDK is configured. `flutter build ios --no-codesign` was blocked by local Xcode/SwiftPM cache permissions in the sandbox.

## App identifiers

- Android application ID: `com.bbsni.challenge`
- iOS display name: `BBSNI`
- Android display name: `BBSNI`
