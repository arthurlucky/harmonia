# Catatan M8.4: redesain bergaya iOS

Dokumen ini menjelaskan apa yang ditambahkan sesuai `RPD.md`, keputusan yang
saya ambil, dan **apa yang belum diuji**. Aplikasi ini tidak di-build maupun
dijalankan saat pengerjaan, jadi semua kode ditulis dan diperiksa secara
statis saja.

Gambar referensi dari `asset.zip` ada di `docs/referensi-ui/`.

## Wajib dilakukan sebelum merge

```bash
dart format .
flutter pub get
flutter analyze
flutter test
```

`dart format` perlu dijalankan karena beberapa baris baru melebihi 80 karakter.
Semua pesan kegagalan dari `analyze` atau `test` akan sangat membantu kalau
ditempel kembali ke saya.

## Pemetaan RPD ke kode

| Permintaan di RPD | Di mana |
|---|---|
| Lirik gaya Apple Music (`lirik-lagu.png`) | `features/player/lyrics_view.dart`, mode lirik di `now_playing_page.dart` |
| Gradien tema otomatis dari artwork | `data/sources/palette_extractor.dart`, `shared/widgets/song_backdrop.dart` |
| Tampilan awal now playing (`tampilan-awal.png`) | `features/player/now_playing_page.dart` (`_ArtworkHero`, `_FullHeader`, `_LyricTeaser`) |
| Panel daftar lagu dari bawah (`list-lagu.png`) | `features/player/queue_panel.dart` |
| Sheet titik tiga lirik (`seting-titik-tiga.png`) | `features/player/lyrics_options_sheet.dart` |
| Bar bawah dengan gelembung geser (`bubble-geser-bottom-bar.png`) | `app/glass_tab_bar.dart`, `app/app_shell.dart` |
| Dynamic Island (`dynamic-island.png`) | `features/island/*`, Kotlin: `IslandView.kt`, `IslandManager.kt` |
| Pilihan kualitas musik | `data/models/audio_quality.dart`, `stream_resolver.dart`, `StreamBridge.kt` |
| Impor/ekspor playlist (CSV) | `data/transfer/*`, `features/transfer/*` |
| Animasi dan ikon iOS | `app/ios_icons.dart`, `app/motion.dart`, tema, router |

Fitur tambahan ("fitur penting lainnya"): kelola antrean (urutkan, hapus, putar
berikutnya, tambah ke antrean), tambah ke playlist dari menu tekan-lama,
putar/ganti nama/hapus playlist, bagikan lagu, volume sistem dan pemilih output
di Now Playing, tab "Kamu", editor lirik dan pencarian lirik manual, serta label
asal antrean ("Sedang diputar: 18 Mix").

## Keputusan yang saya ambil

- **Tombol Audio/Video** di `tampilan-awal.png` tidak dibuat, karena Harmonia
  hanya memutar audio. Tombol palsu lebih membingungkan daripada tidak ada.
- **Terjemahan lirik** memakai endpoint web publik Google Translate, jadi tombolnya
  saya beri nama "Terjemahan lirik" (bukan "AI"). Endpoint ini tidak resmi dan bisa
  berubah atau dibatasi. Kalau gagal, lirik tetap tampil tanpa terjemahan.
- **Romanisasi** berasal dari endpoint yang sama.
- **Tombol tutup (X)** di mini player dihapus karena tidak ada di desain.
  Fungsinya pindah ke menu "⋯" → "Hentikan pemutaran".
- Mini player, tab, dan sheet kini memakai ikon iOS (`CupertinoIcons`). Label tab
  berubah menjadi **Beranda / Cari / Pustaka / Kamu**.
- Penilaian kecocokan lagu saat impor CSV **tidak** memakai `LyricsMatch`,
  karena fungsi itu hanya membandingkan panjang teks dan meloloskan lagu yang
  tidak berhubungan. Saya tulis penilai berbasis kata sendiri (menolak judul yang
  tidak mirip, mengabaikan "(feat. …)" dan "- Remastered", mendukung huruf non-Latin).
- Bug lama diperbaiki: tombol geser waktu lirik dulu menyimpan seluruh objek
  `AppSettings`, yang tidak memuat `debugMode`, sehingga mode debug ikut terhapus.
  Provider lirik juga mengamati seluruh pengaturan, jadi berpotensi fetch ulang
  tiap ada perubahan. Sekarang memakai `SettingsRepository.patch` dan provider
  lirik hanya mengamati host dan sumber.
- Di Flutter 3.41.9 `ReorderableListView` masih memakai `onReorder`;
  `onReorderItem` belum tersedia, jadi antrean memakai `onReorder`.

## Belum diuji (cek di perangkat)

Urutan dari yang paling berisiko:

1. **Dynamic Island.** Overlay native (`IslandView`) digambar manual dengan Canvas.
   Perlu dicek: izin "Tampilkan di atas aplikasi lain", posisi di poni kamera
   (atur *Posisi vertikal*), tombol sebelumnya/putar/berikutnya (dikirim sebagai
   media key ke sesi `audio_service`), tombol lirik yang membuka aplikasi, dan
   pil yang bersembunyi saat aplikasi terbuka atau 20 detik setelah dijeda.
2. **Impor/ekspor CSV** memakai Storage Access Framework
   (`PlatformBridge.kt`). Cek memilih file dari Spotify/Exportify dan menyimpan
   ekspor ke penyimpanan.
3. **Kualitas musik.** Nilai bitrate dari NewPipe dipakai apa adanya. Cek di log
   (logcat, tag `HarmoniaStreams`) bahwa Rendah/Tinggi memang memilih `itag` berbeda.
   "Otomatis" mengandalkan `ConnectivityManager.isActiveNetworkMetered`.
4. **Volume sistem** (`ContentObserver` pada `Settings.System`) dan pemilih
   output (panel volume Android 10+).
5. **Gelembung tab bar**: rasa fisika pegas dan haptic. Konstanta ada di
   `glass_tab_bar.dart` (`_spring`).
6. **Highlight per kata** di lirik. Posisi dari engine hanya update tiap
   ±400 ms, jadi `Ticker` menginterpolasinya (`LyricsView`, `SmoothPosition`).
   Kalau terasa mendahului atau tertinggal, gunakan *Waktu lirik*.
7. **Gradien dari artwork.** Cover hitam-putih menghasilkan abu-abu netral,
   seperti di screenshot.

## Catatan teknis

- `DynamicIslandService` dibuat di `main()`, bukan di widget, karena saat
  aplikasi di latar belakang widget tidak lagi di-build tetapi isolate Dart tetap
  hidup bersama audio service.
- Kualitas "Otomatis" di sisi Dart: `tierFor(...)` → `low | mid | high` dikirim
  ke native; cache URL stream memakai kunci `videoId|tier`.
- Perubahan kualitas berlaku mulai lagu berikutnya (lagu yang sedang diputar
  tetap memakai URL-nya).
- Berkas `lyrics_page.dart` dihapus. Lirik kini bagian dari Now Playing
  (`nowPlayingLyricsModeProvider`), sehingga tombol lirik di Dynamic Island dapat
  membuka layar langsung ke mode lirik.

## Test baru

`playlist_csv_test`, `playlist_importer_test`, `audio_quality_test`,
`queue_management_test`, `palette_test`, `lyrics_extras_test`, dan
`widget_test` yang diperbarui (tab baru, ikon baru, perpindahan tab).
