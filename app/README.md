# lazy app

Flutter Android client for the lazy shop system. Full setup, backend
deployment and APK build instructions are in the
[repository README](../README.md).

## Quick start

```bash
flutter pub get
flutter run ^
  --dart-define=SUPABASE_URL=https://YOUR-PROJECT.supabase.co ^
  --dart-define=SUPABASE_ANON_KEY=YOUR-ANON-KEY
```

Release APK:

```bash
flutter build apk --release ^
  --dart-define=SUPABASE_URL=https://YOUR-PROJECT.supabase.co ^
  --dart-define=SUPABASE_ANON_KEY=YOUR-ANON-KEY
```

Output: `build/app/outputs/flutter-apk/app-release.apk`

## Layout

```
lib/
├── main.dart                 # bootstrap, Supabase init, setup/home switch
├── core/                     # config, theme, number/time formatters
├── models/                   # Sale, ShopSettings
├── services/
│   ├── audio_recorder_service.dart
│   ├── preferences_service.dart
│   ├── sales_repository.dart # Supabase select/update/delete + Realtime stream
│   └── voice_sale_api.dart   # multipart upload to the FastAPI backend
├── screens/                  # setup, home, config error
└── widgets/                  # summary, sale tile, hold-to-talk, forms/dialogs
```

Tests: `flutter test` · Lints: `flutter analyze`
