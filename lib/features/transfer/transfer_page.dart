import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/ios_icons.dart';
import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../data/models/playlist.dart';
import '../../data/models/song.dart';
import '../../data/repositories/library_repository.dart';
import '../../data/repositories/music_repository.dart';
import '../../data/transfer/playlist_csv.dart';
import '../../data/transfer/playlist_importer.dart';
import '../../platform/system_bridge.dart';
import '../../shared/widgets/ios_widgets.dart';
import 'transfer_actions.dart';

const Color _kGroup = HarmoniaColors.surfaceHigh;

enum _Stage { idle, parsed, importing, done }

/// What one imported playlist ended up as.
class _ImportResult {
  const _ImportResult({
    required this.name,
    required this.total,
    required this.matched,
    required this.unmatched,
  });

  final String name;
  final int total;
  final int matched;
  final List<ImportRow> unmatched;
}

/// Import playlists from CSV files exported by other music apps, and export
/// Harmonia's own playlists to CSV.
class TransferPage extends ConsumerStatefulWidget {
  const TransferPage({super.key});

  @override
  ConsumerState<TransferPage> createState() => _TransferPageState();
}

class _TransferPageState extends ConsumerState<TransferPage> {
  _Stage _stage = _Stage.idle;
  CsvImportData? _data;
  bool _split = true;
  bool _cancel = false;
  ImportProgress? _progress;
  List<_ImportResult> _results = const <_ImportResult>[];
  final TextEditingController _name = TextEditingController(
    text: 'Playlist impor',
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickFile() async {
    final String? text = await SystemBridge.instance.pickTextFile();
    if (text == null || !mounted) return;
    final CsvImportData data = PlaylistCsv.parse(text);
    if (data.rows.isEmpty) {
      _snack('Tidak ada lagu yang dikenali di file ini.');
      return;
    }
    setState(() {
      _data = data;
      _stage = _Stage.parsed;
      _split = data.playlists.length > 1;
    });
  }

  Future<void> _startImport() async {
    final CsvImportData? data = _data;
    if (data == null) return;

    final PlaylistImporter importer = PlaylistImporter(
      ref.read(musicRepositoryProvider),
    );
    final LibraryRepository library = ref.read(libraryRepositoryProvider);

    // One target list per playlist name when splitting, else a single list.
    final List<(String, List<ImportRow>)> jobs = <(String, List<ImportRow>)>[];
    if (_split && data.playlists.length > 1) {
      for (final String name in data.playlists) {
        jobs.add((
          name,
          data.rows.where((ImportRow r) => r.playlist == name).toList(),
        ));
      }
      final List<ImportRow> loose = data.rows
          .where((ImportRow r) => r.playlist.isEmpty)
          .toList();
      if (loose.isNotEmpty) jobs.add(('Tanpa playlist', loose));
    } else {
      final String typed = _name.text.trim();
      jobs.add((typed.isEmpty ? 'Playlist impor' : typed, data.rows));
    }

    final int total = jobs.fold<int>(
      0,
      (int sum, (String, List<ImportRow>) job) => sum + job.$2.length,
    );

    setState(() {
      _stage = _Stage.importing;
      _cancel = false;
      _progress = ImportProgress(total: total, processed: 0, matched: 0);
    });

    final List<_ImportResult> results = <_ImportResult>[];
    int processedBefore = 0;
    int matchedBefore = 0;

    for (final (String, List<ImportRow>) job in jobs) {
      if (_cancel) break;
      final ImportOutcome outcome = await importer.run(
        job.$2,
        isCancelled: () => _cancel,
        onProgress: (ImportProgress p) {
          if (!mounted) return;
          setState(() {
            _progress = ImportProgress(
              total: total,
              processed: processedBefore + p.processed,
              matched: matchedBefore + p.matched,
            );
          });
        },
      );
      if (outcome.songs.isNotEmpty) {
        await library.importPlaylist(job.$1, outcome.songs);
      }
      results.add(
        _ImportResult(
          name: job.$1,
          total: job.$2.length,
          matched: outcome.songs.length,
          unmatched: outcome.unmatched,
        ),
      );
      processedBefore += job.$2.length;
      matchedBefore += outcome.songs.length;
    }

    if (!mounted) return;
    setState(() {
      _results = results;
      _stage = _Stage.done;
    });
  }

  void _reset() {
    setState(() {
      _stage = _Stage.idle;
      _data = null;
      _progress = null;
      _results = const <_ImportResult>[];
    });
  }

  @override
  Widget build(BuildContext context) {
    return IosPage(
      title: 'Impor & ekspor',
      children: <Widget>[
        const IosSectionLabel('Impor dari CSV'),
        switch (_stage) {
          _Stage.idle => _buildIdle(),
          _Stage.parsed => _buildParsed(),
          _Stage.importing => _buildImporting(),
          _Stage.done => _buildDone(),
        },
        if (_stage == _Stage.idle || _stage == _Stage.done) ..._buildExport(),
      ],
    );
  }

  // ----------------------------------------------------------------- import

  Widget _buildIdle() {
    return Column(
      children: <Widget>[
        IosGroup(
          color: _kGroup,
          margin: const EdgeInsets.symmetric(horizontal: 16),
          children: <Widget>[
            IosRow(
              title: 'Pilih file CSV',
              subtitle: 'Dari Spotify, Apple Music, YouTube Music, dan lainnya',
              leading: const Icon(AppIcons.download, size: 22),
              trailing: const Icon(AppIcons.chevronRight, size: 16),
              onTap: () => unawaited(_pickFile()),
            ),
          ],
        ),
        const _Note(
          'Kolom dikenali otomatis: judul, artis, album, durasi, serta ID atau '
          'tautan YouTube. Lagu tanpa ID dicocokkan lewat pencarian YouTube '
          'Music, jadi hasilnya adalah versi yang tersedia di sana.\n\n'
          'Spotify: ekspor dengan Exportify. Apple Music dan layanan lain: '
          'ekspor lewat TuneMyMusic atau Soundiiz. YouTube Music: Google '
          'Takeout.',
        ),
      ],
    );
  }

  Widget _buildParsed() {
    final CsvImportData data = _data!;
    final List<String> lists = data.playlists;
    final bool canSplit = lists.length > 1;
    return Column(
      children: <Widget>[
        IosGroup(
          color: _kGroup,
          margin: const EdgeInsets.symmetric(horizontal: 16),
          children: <Widget>[
            IosRow(
              title: '${data.rows.length} lagu ditemukan',
              subtitle: data.headerFound
                  ? 'Kolom: ${data.detectedColumns.toSet().join(', ')}'
                  : 'Tanpa header. Kolom 1 dianggap judul, kolom 2 artis.',
              leading: const Icon(AppIcons.fileText, size: 22),
            ),
            if (canSplit)
              IosSwitchRow(
                title: 'Pisahkan per playlist',
                subtitle:
                    '${lists.length} playlist di file ini: '
                    '${lists.take(3).join(', ')}${lists.length > 3 ? '…' : ''}',
                value: _split,
                onChanged: (bool v) => setState(() => _split = v),
              ),
            if (!(canSplit && _split))
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
                child: TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Nama playlist baru',
                  ),
                ),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton(
                  onPressed: _reset,
                  child: const Text('Batal'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: () => unawaited(_startImport()),
                  child: const Text('Mulai impor'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildImporting() {
    final ImportProgress p =
        _progress ?? const ImportProgress(total: 0, processed: 0, matched: 0);
    return IosGroup(
      color: _kGroup,
      margin: const EdgeInsets.symmetric(horizontal: 16),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const CupertinoActivityIndicator(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _cancel
                          ? 'Membatalkan…'
                          : 'Mencocokkan ${p.processed} dari ${p.total} lagu',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: p.fraction,
                  minHeight: 8,
                  backgroundColor: Colors.white.withValues(alpha: 0.12),
                  color: HarmoniaColors.accent,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '${p.matched} cocok · ${p.missing} tidak ditemukan',
                style: const TextStyle(
                  fontSize: 13,
                  color: HarmoniaColors.textMuted,
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _cancel ? null : () => setState(() => _cancel = true),
                  child: const Text('Batalkan'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDone() {
    final int matched = _results.fold<int>(
      0,
      (int sum, _ImportResult r) => sum + r.matched,
    );
    final int total = _results.fold<int>(
      0,
      (int sum, _ImportResult r) => sum + r.total,
    );
    return Column(
      children: <Widget>[
        IosGroup(
          color: _kGroup,
          margin: const EdgeInsets.symmetric(horizontal: 16),
          children: <Widget>[
            IosRow(
              title: _cancel ? 'Impor dibatalkan' : 'Impor selesai',
              subtitle: '$matched dari $total lagu masuk ke Pustaka',
              leading: Icon(
                matched > 0 ? AppIcons.check : AppIcons.error,
                size: 22,
                color: matched > 0
                    ? const Color(0xFF6FD08C)
                    : const Color(0xFFFF9A9A),
              ),
            ),
            for (final _ImportResult result in _results)
              _ResultTile(result: result),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _reset,
              child: const Text('Selesai'),
            ),
          ),
        ),
      ],
    );
  }

  // ----------------------------------------------------------------- export

  List<Widget> _buildExport() {
    final int likedCount =
        (ref.watch(likedSongsProvider).value ?? const <Song>[]).length;
    final List<PlaylistSummary> playlists =
        ref.watch(playlistsProvider).value ?? const <PlaylistSummary>[];
    return <Widget>[
      const IosSectionLabel('Ekspor ke CSV'),
      IosGroup(
        color: _kGroup,
        margin: const EdgeInsets.symmetric(horizontal: 16),
        children: <Widget>[
          IosRow(
            title: 'Lagu disukai',
            subtitle: '$likedCount lagu',
            leading: const Icon(AppIcons.heart, size: 22),
            trailing: const Icon(AppIcons.upload, size: 18),
            onTap: () => unawaited(
              exportPlaylistCsv(context, ref, name: 'Lagu disukai'),
            ),
          ),
          for (final PlaylistSummary playlist in playlists)
            IosRow(
              title: playlist.name,
              subtitle: '${playlist.trackCount} lagu',
              leading: const Icon(AppIcons.library, size: 22),
              trailing: const Icon(AppIcons.upload, size: 18),
              onTap: () => unawaited(
                exportPlaylistCsv(
                  context,
                  ref,
                  name: playlist.name,
                  playlistId: playlist.id,
                ),
              ),
            ),
          IosRow(
            title: 'Ekspor semuanya',
            subtitle: 'Satu file berisi lagu disukai dan semua playlist',
            leading: const Icon(AppIcons.fileText, size: 22),
            trailing: const Icon(AppIcons.upload, size: 18),
            onTap: () => unawaited(exportEverythingCsv(context, ref)),
          ),
        ],
      ),
      const _Note(
        'File CSV memuat judul, artis, album, durasi, ID video dan tautan, '
        'sehingga bisa diimpor kembali ke Harmonia tanpa pencarian.',
      ),
    ];
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 10, 26, 0),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12.5,
          height: 1.5,
          color: HarmoniaColors.textMuted,
        ),
      ),
    );
  }
}

class _ResultTile extends StatefulWidget {
  const _ResultTile({required this.result});

  final _ImportResult result;

  @override
  State<_ResultTile> createState() => _ResultTileState();
}

class _ResultTileState extends State<_ResultTile> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final _ImportResult result = widget.result;
    final bool hasMissing = result.unmatched.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        IosRow(
          title: result.name,
          subtitle: '${result.matched} dari ${result.total} lagu'
              '${hasMissing ? ' · ${result.unmatched.length} tidak ditemukan' : ''}',
          leading: const Icon(AppIcons.library, size: 22),
          trailing: hasMissing
              ? AnimatedRotation(
                  turns: _open ? 0.25 : 0,
                  duration: Motion.quick,
                  child: const Icon(AppIcons.chevronRight, size: 16),
                )
              : null,
          onTap: hasMissing ? () => setState(() => _open = !_open) : null,
        ),
        AnimatedSize(
          duration: Motion.medium,
          curve: Motion.standard,
          alignment: Alignment.topCenter,
          child: _open
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (final ImportRow row in result.unmatched.take(40))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            row.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              color: HarmoniaColors.textMuted,
                            ),
                          ),
                        ),
                      if (result.unmatched.length > 40)
                        Text(
                          '…dan ${result.unmatched.length - 40} lainnya',
                          style: const TextStyle(
                            fontSize: 13,
                            color: HarmoniaColors.textMuted,
                          ),
                        ),
                      TextButton(
                        onPressed: () {
                          unawaited(
                            Clipboard.setData(
                              ClipboardData(
                                text: result.unmatched
                                    .map((ImportRow r) => r.label)
                                    .join('\n'),
                              ),
                            ),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Daftar disalin ke clipboard.'),
                            ),
                          );
                        },
                        child: const Text('Salin daftar'),
                      ),
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}
