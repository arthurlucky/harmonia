import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/ios_icons.dart';
import '../../app/theme.dart';
import '../../core/constants.dart';
import '../../core/debug_log.dart';
import '../../core/format.dart';
import '../../data/models/app_settings.dart';
import '../../data/repositories/library_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../shared/debug_report.dart';
import '../../shared/widgets/ios_widgets.dart';
import '../player/playback_options_sheet.dart';

/// Page-level group colour: a touch lighter than the page background.
const Color _kGroup = HarmoniaColors.surfaceHigh;

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _clearHistory(
    BuildContext context,
    WidgetRef ref, {
    required bool searchOnly,
  }) async {
    final LibraryRepository repo = ref.read(libraryRepositoryProvider);
    if (searchOnly) {
      await repo.clearSearchHistory();
    } else {
      await repo.clearHistory();
    }
    if (!context.mounted) return;
    _snack(
      context,
      searchOnly ? 'Riwayat pencarian dihapus.' : 'Riwayat putar dihapus.',
    );
  }

  Future<void> _editLyricsHost(
    BuildContext context,
    WidgetRef ref,
    String current,
  ) async {
    final TextEditingController controller = TextEditingController(
      text: current,
    );
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        backgroundColor: HarmoniaColors.surfaceHigh,
        title: const Text('Host LyricsPlus'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'https://lyricsplus.prjktla.my.id',
          ),
          maxLines: 1,
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await ref.read(settingsRepositoryProvider).patch(<String, Object?>{
        'lyricsHost': controller.text.trim(),
      });
    }
    controller.dispose();
  }

  Future<void> _setDebugMode(
    BuildContext context,
    WidgetRef ref,
    bool value,
  ) async {
    await ref.read(settingsRepositoryProvider).patch(<String, Object?>{
      'debugMode': value,
    });
    DebugLog.instance.setEnabled(value);
    if (!context.mounted) return;
    _snack(
      context,
      value
          ? 'Mode debug aktif. Ulangi pemutaran yang gagal.'
          : 'Mode debug nonaktif.',
    );
  }

  Future<void> _pickLyricsSource(
    BuildContext context,
    WidgetRef ref,
    LyricsSourcePref current,
  ) async {
    final LyricsSourcePref? picked = await showModalBottomSheet<LyricsSourcePref>(
      context: context,
      backgroundColor: kSheetBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (BuildContext context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SheetGrabber(),
            for (final LyricsSourcePref pref in LyricsSourcePref.values)
              ListTile(
                title: Text(pref.label),
                trailing: pref == current
                    ? const Icon(AppIcons.check, size: 18)
                    : null,
                onTap: () => Navigator.of(context).pop(pref),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null) return;
    await ref.read(settingsRepositoryProvider).patch(<String, Object?>{
      'lyricsSource': picked.name,
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppSettings settings =
        ref.watch(appSettingsProvider).value ?? const AppSettings();
    final SettingsRepository repo = ref.read(settingsRepositoryProvider);
    void patch(Map<String, Object?> changes) => unawaited(repo.patch(changes));

    return IosPage(
      title: 'Pengaturan',
      children: <Widget>[
        const IosSectionLabel('Pemutaran'),
        IosGroup(
          color: _kGroup,
          margin: const EdgeInsets.symmetric(horizontal: 16),
          children: <Widget>[
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 16, 18, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Kualitas musik',
                    style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: 12),
                  AudioQualitySelector(),
                ],
              ),
            ),
            IosSwitchRow(
              title: 'Hapus audio setelah pindah lagu',
              value: settings.deleteAudioAfterPlay,
              onChanged: (bool v) =>
                  patch(<String, Object?>{'deleteAudioAfterPlay': v}),
            ),
          ],
        ),
        const IosSectionLabel('Tampilan'),
        IosGroup(
          color: _kGroup,
          margin: const EdgeInsets.symmetric(horizontal: 16),
          children: <Widget>[
            IosValueRow(
              title: 'Dynamic Island',
              subtitle: 'Kartu musik melayang di atas aplikasi lain',
              value: settings.islandEnabled ? 'Aktif' : 'Mati',
              onTap: () => context.push('/dynamic-island'),
            ),
          ],
        ),
        const IosSectionLabel('Lirik'),
        IosGroup(
          color: _kGroup,
          margin: const EdgeInsets.symmetric(horizontal: 16),
          children: <Widget>[
            IosValueRow(
              title: 'Sumber lirik',
              value: settings.lyricsSource.label,
              onTap: () => unawaited(
                _pickLyricsSource(context, ref, settings.lyricsSource),
              ),
            ),
            IosValueRow(
              title: 'Host LyricsPlus',
              value: settings.lyricsHost.isEmpty ? 'Bawaan' : settings.lyricsHost,
              onTap: () =>
                  unawaited(_editLyricsHost(context, ref, settings.lyricsHost)),
            ),
            IosSwitchRow(
              title: 'Terjemahan lirik',
              subtitle: 'Menampilkan terjemahan di bawah tiap baris',
              value: settings.lyricsTranslate,
              onChanged: (bool v) =>
                  patch(<String, Object?>{'lyricsTranslate': v}),
            ),
            IosSwitchRow(
              title: 'Romanisasi lirik',
              subtitle: 'Untuk lagu berhuruf non-Latin',
              value: settings.lyricsRomanize,
              onChanged: (bool v) =>
                  patch(<String, Object?>{'lyricsRomanize': v}),
            ),
            IosSwitchRow(
              title: 'Ikuti posisi agen',
              subtitle: 'Vokal kedua ditampilkan di sisi kanan',
              value: settings.lyricsFollowAgent,
              onChanged: (bool v) =>
                  patch(<String, Object?>{'lyricsFollowAgent': v}),
            ),
            IosSwitchRow(
              title: 'Indikator interval',
              subtitle: 'Garis progres saat jeda instrumental panjang',
              value: settings.lyricsShowInterval,
              onChanged: (bool v) =>
                  patch(<String, Object?>{'lyricsShowInterval': v}),
            ),
          ],
        ),
        const IosSectionLabel('Data'),
        IosGroup(
          color: _kGroup,
          margin: const EdgeInsets.symmetric(horizontal: 16),
          children: <Widget>[
            IosValueRow(
              title: 'Impor & ekspor playlist',
              subtitle: 'File CSV dari Spotify, Apple Music, YouTube Music, dll.',
              value: '',
              onTap: () => context.push('/transfer'),
            ),
            IosRow(
              title: 'Hapus riwayat putar',
              leading: const Icon(AppIcons.history, size: 20),
              onTap: () => unawaited(
                _clearHistory(context, ref, searchOnly: false),
              ),
            ),
            IosRow(
              title: 'Hapus riwayat pencarian',
              leading: const Icon(AppIcons.search, size: 20),
              onTap: () =>
                  unawaited(_clearHistory(context, ref, searchOnly: true)),
            ),
          ],
        ),
        const IosSectionLabel('Diagnostik'),
        ListenableBuilder(
          listenable: DebugLog.instance,
          builder: (BuildContext context, Widget? child) {
            final DebugLog log = DebugLog.instance;
            return IosGroup(
              color: _kGroup,
              margin: const EdgeInsets.symmetric(horizontal: 16),
              children: <Widget>[
                IosSwitchRow(
                  title: 'Mode debug',
                  subtitle: 'Merekam detail error pemutaran untuk dilaporkan.',
                  value: settings.debugMode,
                  onChanged: (bool v) =>
                      unawaited(_setDebugMode(context, ref, v)),
                ),
                IosRow(
                  title: 'Salin laporan debug',
                  subtitle: log.hasEntries
                      ? '${log.count} catatan · URL dan token disamarkan'
                      : 'Belum ada catatan',
                  leading: const Icon(AppIcons.copy, size: 20),
                  onTap: log.hasEntries
                      ? () => unawaited(
                          copyDebugReport(
                            context,
                            contextLabel: 'Pengaturan · Diagnostik',
                          ),
                        )
                      : null,
                ),
                IosRow(
                  title: 'Hapus laporan debug',
                  leading: const Icon(AppIcons.trash, size: 20),
                  onTap: log.hasEntries ? log.clear : null,
                ),
              ],
            );
          },
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(26, 8, 26, 0),
          child: Text(
            'Laporan hanya disimpan di perangkat. Salin lalu tempel ke folder '
            'error/ di proyek.',
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: HarmoniaColors.textMuted,
            ),
          ),
        ),
        const IosSectionLabel('Tentang'),
        IosGroup(
          color: _kGroup,
          margin: const EdgeInsets.symmetric(horizontal: 16),
          children: <Widget>[
            const _InfoRow(label: 'Aplikasi', value: AppInfo.name),
            _InfoRow(label: 'Versi', value: buildLabel()),
            const _InfoRow(
              label: 'Katalog musik',
              value: 'YouTube Music (tidak resmi)',
            ),
            const _InfoRow(
              label: 'Mesin audio',
              value: 'just_audio + audio_service',
            ),
            const _InfoRow(label: 'Repository', value: AppInfo.repository),
          ],
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(26, 18, 26, 0),
          child: Text(
            'Harmonia adalah klien tidak resmi dan tidak berafiliasi dengan '
            'Google atau YouTube. Streaming melalui API tidak resmi melanggar '
            'Ketentuan Layanan YouTube, jadi aplikasi ini hanya untuk '
            'penggunaan pribadi dan tidak dapat dipublikasikan di Google '
            'Play.',
            style: TextStyle(
              fontSize: 12,
              height: 1.6,
              color: HarmoniaColors.textMuted,
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(26, 16, 26, 0),
          child: Text(
            'MIT License · dibuat dengan Flutter',
            style: TextStyle(fontSize: 11.5, color: HarmoniaColors.textMuted),
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 14,
                color: HarmoniaColors.textMuted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
