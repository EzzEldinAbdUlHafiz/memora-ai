# MEMORA app

The phone app, in Flutter, for Android and iOS. Build and install steps are in
[../docs/install.md](../docs/install.md#3-phone-app).

The screens and visual design come from
[EzzEldinAbdUlHafiz/memora-ai](https://github.com/EzzEldinAbdUlHafiz/memora-ai) (`mobile/`), adapted
here to this project's backend.

## Commands

| Command | Does |
| --- | --- |
| `flutter pub get` | Fetches the packages. |
| `flutter analyze` | Static checks. |
| `flutter test` | The tests. |
| `flutter build apk --release --target-platform android-arm64` | Builds the Android app. |

Add `--dart-define=API_URL=https://your.address` to build for a backend that is not on
`127.0.0.1:8000`.

## Layout

```
lib/
├── main.dart          starts the app and chooses the first screen
├── api.dart           everything the app says to the backend
├── queue.dart         recordings waiting on the phone until uploaded
├── theme.dart         colours, type, and widgets shared by the screens
└── screens/
    ├── welcome.dart       first-run agreement and sign-in
    ├── home.dart          the recordings list: search, folders, date filter
    ├── record.dart        consent sheet and the recording screen
    ├── session.dart       one recording: notes, transcript, audio player
    ├── tasks.dart         tasks across recordings
    ├── ask.dart           questions (nothing behind it on this backend yet)
    └── settings.dart      connect an assistant, privacy, account
android/  ios/         the platform projects
assets/                fonts, icon, privacy policy and terms
test/app_test.dart     the tests, on made-up data
```

## How it talks to the backend

Only `api.dart` knows the backend's routes. The screens were written for a different server, so
`api.dart` also turns this backend's answers into the shapes the screens expect. To change what the
backend sends, change it there.

Android only: `android/app/src/main/kotlin/.../RecordingService.kt` keeps recording alive while the
screen is locked.

## Not working yet

- **Ask** shows a message that the server does not do this yet.
- **A forgotten password** cannot be reset: the backend sends no email.
- **iOS** has not been built or run from this project.
