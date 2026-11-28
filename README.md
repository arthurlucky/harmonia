# Harmonia

A YouTube Music client for Android, built with Flutter.

> **Status:** M0 — build pipeline. The app currently boots to a branded splash
> screen while the music features are being built.

## Downloads

Every push to `main` produces signed-with-debug-key APKs you can install:

1. Open the **Actions** tab → latest **Build** run.
2. Download the **harmonia-apk** artifact.
3. Install `harmonia-*-arm64-v8a.apk` on a modern Android phone
   (use `armeabi-v7a` for older 32-bit devices, `x86_64` for emulators).

Tags matching `v*` also publish a GitHub Release with the same APKs attached.

## Build locally

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```

Requires Flutter 3.41.9 (Dart 3.11) and JDK 17.

## Project layout

```
lib/
├── main.dart        app entry + theme
├── app/             router, shell, theme (M1)
├── core/            http client, cache, errors, utils (M1)
├── data/            models, sources, repositories, local db (M1–M2)
├── features/        home, search, album, artist, playlist, player, library (M2–M4)
└── shared/          reusable widgets (M1)
```

## Roadmap

| Milestone | Scope |
|---|---|
| **M0** | Repo, CI, first APK artifact ✅ |
| M1 | App shell, routing, Riverpod, local database |
| M2 | YouTube Music data (search, browse, album, artist, playlist) |
| M3 | Playback: `just_audio` + `audio_service` |
| M4 | UI polish: home shelves, now playing, library |
| M5 | Release signing, `v1.0.0` |

## Legal

Harmonia is an unofficial client and is not affiliated with, endorsed by, or
sponsored by Google or YouTube. Streaming content through unofficial APIs is
against the YouTube Terms of Service, so this project is for personal,
educational use and cannot be distributed on Google Play.

## License

MIT — see [LICENSE](LICENSE).
