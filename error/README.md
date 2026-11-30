# Error reports

Paste copied debug reports here, for example:

```
error/playback-2026-11-30-1656.txt
```

To capture one:

1. Open **Pengaturan → Diagnostik** and enable **Mode debug**.
2. Reproduce the playback failure.
3. Tap the copy icon next to **Coba lagi** on Now Playing, or use
   **Pengaturan → Salin laporan debug**.
4. Paste the text into a file in this folder.

Reports are sanitized before they reach the clipboard: signed stream URLs,
query strings, tokens and secret header values are redacted. Review the text
before committing it, since it still contains the app version, platform, track
title and video id.
