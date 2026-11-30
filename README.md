# Harmonia

A YouTube Music client for Android, built with Flutter. Clean, fast, beautiful—with iOS 26-inspired Liquid Glass design.

> **Status:** M8.3 — playback fix: stream headers are now passed directly to
> ExoPlayer instead of through just_audio's local cleartext proxy, which modern
> Android blocks by default (the cause of the opaque `(0) Source error`). Debug
> mode, NewPipe extraction, M5–M7 reliability, Liquid Glass and playback options
> remain in place.

## Downloads

Every push to `main` produces release APKs (signed with the debug key) you can
install right away:

1. Open the **Actions** tab → latest **Build** run.
2. Download the **harmonia-apk** artifact.
3. Install `harmonia-*-arm64-v8a.apk` on a modern Android phone
   (use `armeabi-v7a` for older 32-bit devices, `x86_64` for emulators).

Tags matching `v*` also publish a GitHub Release with the same APKs attached —
[latest release](https://github.com/arthurlucky/harmonia/releases/latest).

## What works today

- Persistent shell with Home / Cari / Library tabs (`go_router`
  `StatefulShellRoute`).
- **Liquid Glass design system** — frosted-glass containers, buttons, cards,
  app bars and sheets (`lib/app/liquid_glass.dart`), used by the floating
  navigation pill, mini player, now-playing header, queue sheet, home hero,
  search field and lyrics screen.
- **Ambient now playing** — the player derives a two-tone gradient from the
  current artwork with `ColorScheme.fromImageProvider` and animates between
  tracks, so the glass controls always have colour behind them.
- **Live YouTube Music catalogue** (unofficial InnerTube `WEB_REMIX` client):
  - home feed with “Quick picks” and playlist carousels,
  - search filtered by song / album / artist / playlist, debounced 350 ms,
  - album, artist and playlist pages with track lists and “related” shelves.
- **Real playback** (`just_audio` + `audio_service` + `audio_session`):
  - queue, play/pause, next/previous, seek, shuffle and off/all/one repeat,
  - background playback with a media notification, lock-screen controls and
    headset buttons,
  - stream URLs resolved on demand, cached until they expire, and the next
    track prefetched in the background,
  - **NewPipe Extractor** running natively in the Android host for stream
    resolution: it handles signature and `n`-parameter deciphering (which raw
    InnerTube clients cannot do without a JavaScript runtime) and reports the
    `User-Agent` the URL was minted for, so playback does not 403 or stall,
  - URLs are played directly with the matching headers, handed to ExoPlayer
    natively rather than through a local HTTP proxy, so seeking stays responsive
    instead of waiting for a full download,
  - `youtube_explode_dart` (`ANDROID_MUSIC`, `ANDROID_VR`, `IOS`) and a
    SDK-less `ANDROID` player request remain as Dart-only safety nets,
  - automatic retry with backoff and a one-tap “Coba lagi” on failure,
  - **playback options** in a glass sheet: sleep timer (15/30/45/60 min) with a
    live countdown, 0.75×–2× speed and Android skip-silence,
  - **audio cache directory** with startup quota cleanup and partial-file
    sweep, ready for the M9 offline-download feature,
  - **word-synced karaoke lyrics** via BiniLyrics (LyricsPlus) + LRCLIB fallback
    with syllable-level highlighting and customizable time offset.
- **Debug mode** (Settings → Diagnostik): records resolver backend, stream
  `itag`/MIME, header names and player errors. When a track fails, tap the copy
  icon next to “Coba lagi” (or Settings → Salin laporan debug), then save the
  text under `error/`. Signed URLs, query strings and tokens are redacted.
- Local storage (sembast, reactive): liked songs, play history, local
  playlists, search history.
- Material 3 dark theme with a custom gold/violet palette.

## Known limitations

- YouTube Music serves anonymous sessions inconsistently. Some tracks are
  region-restricted or unplayable without an account; the player surfaces the
  reason instead of failing silently.
- Stream URLs expire after a few hours. Harmonia re-resolves a track when it is
  (re)started, so long paused queues are fine, but an already-loaded URL that
  expires mid-playback will need a manual replay.
- Only progressive audio (`itag` 140/251 style) is used — no high-bitrate
  premium streams, since no account is involved.

## Debug mode

Playback diagnostics are off by default. To capture a failure:

1. Open **Pengaturan → Diagnostik** and enable **Mode debug**.
2. Reproduce the playback error.
3. Tap the copy icon next to **Coba lagi** on Now Playing, or use
   **Pengaturan → Salin laporan debug**.
4. Paste the text into a file such as `error/playback-2026-11-30.txt`.

The report contains the app version, platform, resolver backend, `itag`/MIME,
header names and the player error. Signed stream URLs, query strings, tokens
and secret header values are redacted before they reach the buffer. Reports
stay in memory on the device; nothing is uploaded.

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
├── main.dart              app entry: audio service, database
├── app/                   app widget, router, shell, theme
├── core/                  constants, formatting, JSON cache, debug log
├── data/
│   ├── db/                sembast store + provider
│   ├── models/            Song, MediaCard/MediaShelf, PlaylistSummary
│   ├── repositories/      LibraryRepository, MusicRepository + providers
│   └── sources/           InnerTube client/parser, stream resolver
├── features/
│   ├── home/              greeting, liked hero, live shelves, history
│   ├── search/            filters, debounce, live results
│   ├── browse/            album / artist / playlist page
│   ├── library/           liked songs, playlists, history
│   ├── player/            audio handler, mini player, now playing
│   └── settings/          about, data cleanup, legal notice
└── shared/widgets/        Artwork, SongTile, MediaCardTile, ShelfView, …
```

## Tests

`flutter test` covers the app shell, a real search → album → play flow (with a
fake music repository and a fake audio engine) and the local store. The
InnerTube parser is tested against trimmed, real YouTube Music responses in
`test/fixtures/`, so layout regressions are caught without touching the
network.

## Roadmap

| Milestone | Scope |
|---|---|
| M0 | Repo, CI, first APK artifact ✅ |
| M1 | App shell, routing, Riverpod, local store ✅ |
| M2 | YouTube Music data (search, browse, album, artist, playlist) ✅ |
| M3 | Playback: `just_audio` + `audio_service` ✅ |
| M4 | Audio caching, karaoke lyrics (BiniLyrics + LRCLIB), app settings ✅ |
| M5 | Multi-backend stream extraction, retry, next-track prefetch ✅ |
| M6 | Liquid Glass rollout + ambient now-playing ✅ |
| M7 | Sleep timer, playback speed, skip-silence ✅ |
| M8 | NewPipe stream extraction + header-correct playback ✅ |
| M8.2 | Debug mode with sanitized, copyable playback reports ✅ |
| M8.3 | Direct ExoPlayer headers (no blocked cleartext proxy) ✅ |
| M9 | Offline downloads, 10-band equalizer, listening recap |

## Legal

Harmonia is an unofficial client and is not affiliated with, endorsed by, or
sponsored by Google or YouTube. Streaming content through unofficial APIs is
against the YouTube Terms of Service, so this project is for personal,
educational use and cannot be distributed on Google Play.

Stream extraction uses [NewPipe Extractor](https://github.com/TeamNewPipe/NewPipeExtractor),
which is licensed under GPLv3. The rest of Harmonia is MIT.

## License

MIT — see [LICENSE](LICENSE).
