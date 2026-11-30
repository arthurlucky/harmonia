import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/constants.dart';
import '../../core/debug_log.dart';
import '../../core/format.dart';
import '../../data/db/store_provider.dart';
import '../../data/repositories/library_repository.dart';
import '../../shared/debug_report.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          searchOnly
              ? 'Riwayat pencarian dihapus.'
              : 'Riwayat putar dihapus.',
        ),
      ),
    );
  }

  Future<void> _editLyricsHost(
    BuildContext context,
    WidgetRef ref,
    Map<String, Object?> prefs,
    String current,
  ) async {
    final TextEditingController controller =
        TextEditingController(text: current);
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Host LyricsPlus'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'https://lyricsplus.prjktla.my.id',
            border: OutlineInputBorder(),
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
      await ref.read(localStoreProvider).writeSetting(
        <String, Object?>{
          ...prefs,
          'lyricsHost': controller.text.trim(),
        },
      );
    }
    controller.dispose();
  }

  Future<void> _setDebugMode(
    BuildContext context,
    WidgetRef ref,
    Map<String, Object?> prefs,
    bool value,
  ) async {
    await ref.read(localStoreProvider).writeSetting(<String, Object?>{
      ...prefs,
      'debugMode': value,
    });
    DebugLog.instance.setEnabled(value);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          value
              ? 'Mode debug aktif. Ulangi pemutaran yang gagal.'
              : 'Mode debug nonaktif.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => _back(context),
          icon: const Icon(Icons.arrow_back_rounded, size: 22),
        ),
        title: const Text('Pengaturan'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: <Widget>[
          const _SectionLabel('Pemutaran'),
          StreamBuilder<Map<String, Object?>>(
            stream: ref.watch(localStoreProvider).watchSettings(),
            builder: (BuildContext context,
                AsyncSnapshot<Map<String, Object?>> snapshot) {
              final Map<String, Object?> prefs =
                  snapshot.data ?? <String, Object?>{};
              final bool deleteAfter =
                  prefs['deleteAudioAfterPlay'] as bool? ?? true;
              return CheckboxListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                title: const Text(
                  'Hapus audio setelah pindah lagu',
                  style: TextStyle(fontSize: 14.5),
                ),
                value: deleteAfter,
                onChanged: (bool? v) => unawaited(
                  ref.read(localStoreProvider).writeSetting(
                    <String, Object?>{
                      ...prefs,
                      'deleteAudioAfterPlay': v ?? true
                    },
                  ),
                ),
              );
            },
          ),
          const Divider(height: 32),
          const _SectionLabel('Diagnostik'),
          StreamBuilder<Map<String, Object?>>(
            stream: ref.watch(localStoreProvider).watchSettings(),
            builder: (
              BuildContext context,
              AsyncSnapshot<Map<String, Object?>> snapshot,
            ) {
              final Map<String, Object?> prefs =
                  snapshot.data ?? <String, Object?>{};
              final bool debug = prefs['debugMode'] as bool? ?? false;
              return ListenableBuilder(
                listenable: DebugLog.instance,
                builder: (BuildContext context, Widget? child) {
                  final DebugLog log = DebugLog.instance;
                  return Column(
                    children: <Widget>[
                      SwitchListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 4,
                        ),
                        title: const Text(
                          'Mode debug',
                          style: TextStyle(fontSize: 14.5),
                        ),
                        subtitle: const Text(
                          'Merekam detail error pemutaran untuk dilaporkan.',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: debug,
                        onChanged: (bool? value) => unawaited(
                          _setDebugMode(context, ref, prefs, value ?? false),
                        ),
                      ),
                      ListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 20),
                        leading: const Icon(Icons.copy_rounded, size: 20),
                        title: const Text(
                          'Salin laporan debug',
                          style: TextStyle(fontSize: 14.5),
                        ),
                        subtitle: Text(
                          log.hasEntries
                              ? '${log.count} catatan · URL dan token '
                                    'disamarkan'
                              : 'Belum ada catatan',
                          style: const TextStyle(fontSize: 12),
                        ),
                        enabled: log.hasEntries,
                        onTap: log.hasEntries
                            ? () => unawaited(
                                copyDebugReport(
                                  context,
                                  contextLabel: 'Pengaturan · Diagnostik',
                                ),
                              )
                            : null,
                      ),
                      ListTile(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 20),
                        leading: const Icon(
                          Icons.delete_outline_rounded,
                          size: 20,
                        ),
                        title: const Text(
                          'Hapus laporan debug',
                          style: TextStyle(fontSize: 14.5),
                        ),
                        enabled: log.hasEntries,
                        onTap: log.hasEntries ? log.clear : null,
                      ),
                      const Padding(
                        padding: EdgeInsets.fromLTRB(20, 2, 20, 8),
                        child: Text(
                          'Laporan hanya disimpan di perangkat. Salin lalu '
                          'tempel ke folder error/ di proyek.',
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.5,
                            color: HarmoniaColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
          const Divider(height: 32),
          const _SectionLabel('Lirik'),
          StreamBuilder<Map<String, Object?>>(
            stream: ref.watch(localStoreProvider).watchSettings(),
            builder: (BuildContext context,
                AsyncSnapshot<Map<String, Object?>> snapshot) {
              final Map<String, Object?> prefs =
                  snapshot.data ?? <String, Object?>{};
              final String host = prefs['lyricsHost'] as String? ?? '';
              return ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                title: const Text(
                  'Host LyricsPlus',
                  style: TextStyle(fontSize: 14.5),
                ),
                subtitle: Text(
                  host.isEmpty ? '(Bawaan)' : host,
                  style: const TextStyle(fontSize: 12),
                ),
                onTap: () => _editLyricsHost(context, ref, prefs, host),
              );
            },
          ),
          const Divider(height: 32),
          const _SectionLabel('Tentang'),
          const _InfoTile(label: 'Aplikasi', value: AppInfo.name),
          _InfoTile(label: 'Versi', value: buildLabel()),
          const _InfoTile(
            label: 'Katalog musik',
            value: 'YouTube Music (tidak resmi)',
          ),
          const _InfoTile(
            label: 'Mesin audio',
            value: 'just_audio + audio_service · M8.2',
          ),
          const _InfoTile(label: 'Repository', value: AppInfo.repository),
          const Divider(height: 32),
          const _SectionLabel('Data lokal'),
          ListTile(
            leading: const Icon(Icons.history_rounded, size: 20),
            title: const Text(
              'Hapus riwayat putar',
              style: TextStyle(fontSize: 14.5),
            ),
            onTap: () => unawaited(
              _clearHistory(context, ref, searchOnly: false),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.search_off_rounded, size: 20),
            title: const Text(
              'Hapus riwayat pencarian',
              style: TextStyle(fontSize: 14.5),
            ),
            onTap: () =>
                unawaited(_clearHistory(context, ref, searchOnly: true)),
          ),
          const Divider(height: 32),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'Harmonia adalah klien tidak resmi dan tidak berafiliasi dengan '
              'Google atau YouTube. Streaming melalui API tidak resmi '
              'melanggar Ketentuan Layanan YouTube, jadi aplikasi ini hanya '
              'untuk penggunaan pribadi dan tidak dapat dipublikasikan di '
              'Google Play.',
              style: TextStyle(
                fontSize: 12,
                height: 1.6,
                color: HarmoniaColors.textMuted,
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'MIT License · dibuat dengan Flutter',
              style: TextStyle(
                fontSize: 11.5,
                color: HarmoniaColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      child: Text(
        label.toUpperCase(),
        style: const TextStyle(
          fontSize: 10.5,
          letterSpacing: 1.8,
          color: HarmoniaColors.textMuted,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: HarmoniaColors.textMuted,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
