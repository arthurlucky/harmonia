# Harmonia

A YouTube Music client for Android, built with Flutter.

> **Status:** M1 — app shell. Three tabs, a working mini player (simulated
> playback), local database for liked songs, playlists and history. The real
> YouTube Music catalogue lands in M2 and real audio in M3.

## Downloads

Every push to `main` produces release APKs (signed with the debug key) you can
install right away:

1. Open the **Actions** tab → latest **Build** run.
2. Download the **harmonia-apk** artifact.
3. Install `harmonia-*-arm64-v8a.apk` on a modern Android phone
   (use `armeabi-v7a` for older 32-bit devices, `x86_64` for emulators).

Tags matching `v*` also publish a GitHub Release with the same APKs attached.

## What works today

- Persistent shell with Home / Cari / Library tabs (`go_router`
  `StatefulShellRoute`).
- Mini player + full now-playing screen, driven by Riverpod state.
- Local SQLite (drift) storage: liked songs, play history, local playlists,
  search history.
- Material 3 dark theme with a custom gold/violet palette.

## Build locally

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```

Requires Flutter 3.41.9 (Dart 3.11) and JDK 17. Generated drift code
(`*.g.dart`) is intentionally not committed — CI generates it before every
build.

## Project layout

```
lib/
├── main.dart              app entry, database bootstrap
├── app/                   app widget, router, shell, theme
├── core/                  constants, demo data, helpers
├── data/
│   ├── db/                drift database + provider
│   ├── models/            Song, PlaylistSummary
│   └── repositories/      LibraryRepository + stream providers
├── features/
│   ├── home/              greeting, liked hero, demo tracks, history
│   ├── search/            search field + local search history
│   ├── library/           liked songs, playlists, history
│   ├── player/            playback state, mini player, now playing
│   └── settings/          about, data cleanup, legal notice
└── shared/widgets/        Artwork, SongTile, EmptyState, SectionHeader
```

## Roadmap

| Milestone | Scope |
|---|---|
| M0 | Repo, CI, first APK artifact ✅ |
| **M1** | App shell, routing, Riverpod, drift database ✅ |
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
