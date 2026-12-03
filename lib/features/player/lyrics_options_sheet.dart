import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/ios_icons.dart';
import '../../app/theme.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/lyrics.dart';
import '../../data/models/song.dart';
import '../../data/repositories/lyrics_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/sources/lyrics_client.dart';
import '../../data/sources/lyrics_parser.dart';
import '../../shared/widgets/ios_widgets.dart';

/// Languages offered for lyric translation: (code, name).
const List<(String, String)> kTranslateLanguages = <(String, String)>[
  ('id', 'Indonesia'),
  ('en', 'English'),
  ('ja', '日本語'),
  ('ko', '한국어'),
  ('zh-CN', '中文'),
  ('es', 'Español'),
  ('pt', 'Português'),
  ('fr', 'Français'),
  ('de', 'Deutsch'),
];

String _languageName(String code) {
  for (final (String, String) entry in kTranslateLanguages) {
    if (entry.$1 == code) return entry.$2;
  }
  return code;
}

String _offsetLabel(int ms) {
  if (ms == 0) return 'Tidak digeser';
  final String sign = ms > 0 ? '+' : '−';
  final String seconds = (ms.abs() / 1000).toStringAsFixed(1).replaceAll('.', ',');
  return '$sign$seconds dtk';
}

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// The sheet behind the "⋯" button on the lyrics screen.
Future<void> showLyricsOptionsSheet(BuildContext context, Song song) {
  return showHarmoniaSheet<void>(
    context,
    builder: (BuildContext context) => _LyricsOptionsSheet(song: song),
  );
}

class _LyricsOptionsSheet extends ConsumerWidget {
  const _LyricsOptionsSheet({required this.song});

  final Song song;

  Future<void> _reload(BuildContext context, WidgetRef ref) async {
    final LyricsRepository repo = ref.read(lyricsRepositoryProvider);
    if (await repo.hasCustom(song.id)) {
      if (!context.mounted) return;
      final bool? confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          backgroundColor: HarmoniaColors.surfaceHigh,
          title: const Text('Muat ulang lirik?', style: TextStyle(fontSize: 18)),
          content: const Text(
            'Lirik yang kamu ubah atau pilih sendiri untuk lagu ini akan '
            'dihapus, lalu lirik diambil lagi dari sumber.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Muat ulang'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      await repo.clearCustom(song.id);
    }
    ref.invalidate(lyricsProvider(song));
    if (!context.mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _copy(BuildContext context, WidgetRef ref) async {
    final Lyrics? lyrics = ref.read(lyricsProvider(song)).value;
    if (lyrics == null || lyrics.isEmpty) {
      _snack(context, 'Belum ada lirik untuk disalin.');
      return;
    }
    final String text = lyrics.lines
        .map((LyricLine line) => line.text)
        .join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    Navigator.of(context).pop();
    _snack(context, 'Lirik disalin ke clipboard.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppSettings settings =
        ref.watch(appSettingsProvider).value ?? const AppSettings();
    final SettingsRepository repo = ref.read(settingsRepositoryProvider);

    void patch(Map<String, Object?> changes) => unawaited(repo.patch(changes));

    return Container(
      decoration: const BoxDecoration(
        color: kSheetBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SheetGrabber(),
              Row(
                children: <Widget>[
                  Expanded(
                    child: IosTile(
                      icon: AppIcons.edit,
                      label: 'Ubah',
                      onTap: () {
                        final Lyrics? current = ref
                            .read(lyricsProvider(song))
                            .value;
                        Navigator.of(context).pop();
                        unawaited(showLyricsEditor(context, ref, song, current));
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: IosTile(
                      icon: AppIcons.refresh,
                      label: 'Muat ulang',
                      onTap: () => unawaited(_reload(context, ref)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: IosTile(
                      icon: AppIcons.search,
                      label: 'Cari',
                      onTap: () {
                        Navigator.of(context).pop();
                        unawaited(showLyricsSearch(context, ref, song));
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: IosTile(
                      icon: AppIcons.copy,
                      label: 'Salin',
                      onTap: () => unawaited(_copy(context, ref)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              IosGroup(
                children: <Widget>[
                  IosSwitchRow(
                    title: 'Terjemahan lirik',
                    icon: AppIcons.translate,
                    value: settings.lyricsTranslate,
                    onChanged: (bool v) => patch(<String, Object?>{
                      'lyricsTranslate': v,
                    }),
                  ),
                  if (settings.lyricsTranslate)
                    IosValueRow(
                      title: 'Bahasa terjemahan',
                      value: _languageName(settings.translateTarget),
                      onTap: () => unawaited(_pickLanguage(context, ref)),
                    ),
                  IosSwitchRow(
                    title: 'Ikuti posisi agen',
                    subtitle:
                        'Sejajarkan lirik berdasarkan peran agen '
                        '(mis. vokal latar)',
                    icon: AppIcons.lyrics,
                    value: settings.lyricsFollowAgent,
                    onChanged: (bool v) => patch(<String, Object?>{
                      'lyricsFollowAgent': v,
                    }),
                  ),
                  IosSwitchRow(
                    title: 'Tampilkan indikator interval',
                    subtitle:
                        'Tampilkan garis progres saat jeda instrumental '
                        'panjang',
                    icon: AppIcons.lyrics,
                    value: settings.lyricsShowInterval,
                    onChanged: (bool v) => patch(<String, Object?>{
                      'lyricsShowInterval': v,
                    }),
                  ),
                  IosValueRow(
                    title: 'Sumber lirik',
                    value: settings.lyricsSource.label,
                    icon: AppIcons.search,
                    onTap: () => unawaited(_pickSource(context, ref)),
                  ),
                  IosValueRow(
                    title: 'Waktu lirik',
                    value: _offsetLabel(settings.lyricsOffsetMs),
                    icon: AppIcons.next,
                    onTap: () => unawaited(_showOffsetSheet(context)),
                  ),
                  IosSwitchRow(
                    title: 'Romanisasi lirik lagu saat ini',
                    icon: AppIcons.translate,
                    value: settings.lyricsRomanize,
                    onChanged: (bool v) => patch(<String, Object?>{
                      'lyricsRomanize': v,
                    }),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickLanguage(BuildContext context, WidgetRef ref) {
    final String current = ref
        .read(appSettingsProvider)
        .maybeWhen(
          data: (AppSettings s) => s.translateTarget,
          orElse: () => 'id',
        );
    return showHarmoniaSheet<void>(
      context,
      builder: (BuildContext context) => _PickerSheet<String>(
        title: 'Bahasa terjemahan',
        current: current,
        options: <(String, String)>[
          for (final (String, String) lang in kTranslateLanguages)
            (lang.$1, lang.$2),
        ],
        onPick: (String code) => ref.read(settingsRepositoryProvider).patch(
          <String, Object?>{'translateTarget': code},
        ),
      ),
    );
  }

  Future<void> _pickSource(BuildContext context, WidgetRef ref) {
    final LyricsSourcePref current = ref
        .read(appSettingsProvider)
        .maybeWhen(
          data: (AppSettings s) => s.lyricsSource,
          orElse: () => LyricsSourcePref.auto,
        );
    return showHarmoniaSheet<void>(
      context,
      builder: (BuildContext context) => _PickerSheet<LyricsSourcePref>(
        title: 'Sumber lirik',
        current: current,
        options: <(LyricsSourcePref, String)>[
          for (final LyricsSourcePref pref in LyricsSourcePref.values)
            (pref, pref.label),
        ],
        footnote:
            'Otomatis mencoba BiniLyrics (per kata) lebih dulu, lalu LRCLIB.',
        onPick: (LyricsSourcePref pref) => ref
            .read(settingsRepositoryProvider)
            .patch(<String, Object?>{'lyricsSource': pref.name}),
      ),
    );
  }

  Future<void> _showOffsetSheet(BuildContext context) {
    return showHarmoniaSheet<void>(
      context,
      builder: (BuildContext context) => const _OffsetSheet(),
    );
  }
}

/// A short sheet that lists options with a check mark on the current one.
class _PickerSheet<T> extends StatelessWidget {
  const _PickerSheet({
    required this.title,
    required this.current,
    required this.options,
    required this.onPick,
    this.footnote,
  });

  final String title;
  final T current;
  final List<(T, String)> options;
  final Future<void> Function(T value) onPick;
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: kSheetBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SheetGrabber(),
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IosGroup(
                children: <Widget>[
                  for (final (T, String) option in options)
                    IosRow(
                      title: option.$2,
                      trailing: option.$1 == current
                          ? const Icon(AppIcons.check, size: 18)
                          : null,
                      onTap: () async {
                        await onPick(option.$1);
                        if (context.mounted) Navigator.of(context).pop();
                      },
                    ),
                ],
              ),
              if (footnote != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
                  child: Text(
                    footnote!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: HarmoniaColors.textMuted,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fine adjustment of the lyric timing: positive shows lines earlier.
class _OffsetSheet extends ConsumerWidget {
  const _OffsetSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final int offset =
        ref.watch(appSettingsProvider).value?.lyricsOffsetMs ?? 0;
    final SettingsRepository repo = ref.read(settingsRepositoryProvider);

    void change(int deltaMs) {
      final int next = (offset + deltaMs).clamp(-10000, 10000).toInt();
      unawaited(repo.patch(<String, Object?>{'lyricsOffsetMs': next}));
    }

    Widget step(String label, int deltaMs) => Expanded(
      child: GestureDetector(
        onTap: () => change(deltaMs),
        child: Container(
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: kSheetCard,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(
            label,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );

    return Container(
      decoration: const BoxDecoration(
        color: kSheetBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const SheetGrabber(),
              const Text(
                'Waktu lirik',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              Text(
                _offsetLabel(offset),
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  color: HarmoniaColors.accent,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Plus menampilkan lirik lebih awal, minus lebih lambat.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: HarmoniaColors.textMuted),
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  step('−0,5', -500),
                  const SizedBox(width: 8),
                  step('−0,1', -100),
                  const SizedBox(width: 8),
                  step('+0,1', 100),
                  const SizedBox(width: 8),
                  step('+0,5', 500),
                ],
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: offset == 0 ? null : () => change(-offset),
                child: const Text('Atur ulang'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------- editor

/// Lets the user type or paste their own lyrics (LRC or plain text).
Future<void> showLyricsEditor(
  BuildContext context,
  WidgetRef ref,
  Song song,
  Lyrics? current,
) {
  final String initial = current == null ? '' : LyricsParser.toLrc(current);
  return showHarmoniaSheet<void>(
    context,
    builder: (BuildContext context) =>
        _LyricsEditorSheet(song: song, initialText: initial),
  );
}

class _LyricsEditorSheet extends ConsumerStatefulWidget {
  const _LyricsEditorSheet({required this.song, required this.initialText});

  final Song song;
  final String initialText;

  @override
  ConsumerState<_LyricsEditorSheet> createState() => _LyricsEditorSheetState();
}

class _LyricsEditorSheetState extends ConsumerState<_LyricsEditorSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialText,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final LyricsRepository repo = ref.read(lyricsRepositoryProvider);
    final String text = _controller.text.trim();
    if (text.isEmpty) {
      await repo.clearCustom(widget.song.id);
    } else {
      await repo.saveCustom(widget.song.id, text);
    }
    ref.invalidate(lyricsProvider(widget.song));
    if (!mounted) return;
    Navigator.of(context).pop();
    _snack(
      context,
      text.isEmpty ? 'Lirik kustom dihapus.' : 'Lirik disimpan.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final double keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Container(
      height: MediaQuery.sizeOf(context).height * 0.86,
      padding: EdgeInsets.only(bottom: keyboard),
      decoration: const BoxDecoration(
        color: kSheetBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: Column(
        children: <Widget>[
          const SheetGrabber(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Batal'),
                ),
                const Expanded(
                  child: Text(
                    'Ubah lirik',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
                TextButton(
                  onPressed: () => unawaited(_save()),
                  child: const Text(
                    'Simpan',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
            child: Text(
              'Format LRC: [00:12.50] baris lirik. Tanpa penanda waktu, lirik '
              'tampil statis. Kosongkan lalu simpan untuk memakai lirik '
              'otomatis lagi.',
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: Colors.white.withValues(alpha: 0.55),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: kSheetCard,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: TextField(
                  controller: _controller,
                  expands: true,
                  maxLines: null,
                  minLines: null,
                  textAlignVertical: TextAlignVertical.top,
                  keyboardType: TextInputType.multiline,
                  style: const TextStyle(fontSize: 15, height: 1.4),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    hintText: '[00:12.50] Baris pertama\n[00:16.00] Baris kedua',
                    filled: false,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------- search

/// Searches LRCLIB by title and artist for lyrics to use with [song].
Future<void> showLyricsSearch(BuildContext context, WidgetRef ref, Song song) {
  return showHarmoniaSheet<void>(
    context,
    builder: (BuildContext context) => _LyricsSearchSheet(song: song),
  );
}

class _LyricsSearchSheet extends ConsumerStatefulWidget {
  const _LyricsSearchSheet({required this.song});

  final Song song;

  @override
  ConsumerState<_LyricsSearchSheet> createState() => _LyricsSearchSheetState();
}

class _LyricsSearchSheetState extends ConsumerState<_LyricsSearchSheet> {
  late final TextEditingController _title = TextEditingController(
    text: widget.song.title,
  );
  late final TextEditingController _artist = TextEditingController(
    text: widget.song.artist,
  );
  List<LyricsCandidate>? _results;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    unawaited(_search());
  }

  @override
  void dispose() {
    _title.dispose();
    _artist.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final String title = _title.text.trim();
    if (title.isEmpty) return;
    setState(() => _loading = true);
    final List<LyricsCandidate> found = await ref
        .read(lyricsRepositoryProvider)
        .search(title, _artist.text.trim());
    if (!mounted) return;
    setState(() {
      _results = found;
      _loading = false;
    });
  }

  Future<void> _apply(LyricsCandidate candidate) async {
    await ref
        .read(lyricsRepositoryProvider)
        .saveCustom(widget.song.id, LyricsParser.toLrc(candidate.lyrics));
    ref.invalidate(lyricsProvider(widget.song));
    if (!mounted) return;
    Navigator.of(context).pop();
    _snack(context, 'Lirik diterapkan.');
  }

  @override
  Widget build(BuildContext context) {
    final double keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final List<LyricsCandidate>? results = _results;
    return Container(
      height: MediaQuery.sizeOf(context).height * 0.86,
      padding: EdgeInsets.only(bottom: keyboard),
      decoration: const BoxDecoration(
        color: kSheetBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: Column(
        children: <Widget>[
          const SheetGrabber(),
          const Text(
            'Cari lirik',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Column(
              children: <Widget>[
                _field(_title, 'Judul lagu'),
                const SizedBox(height: 8),
                _field(_artist, 'Artis (opsional)'),
              ],
            ),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(28),
              child: CircularProgressIndicator(strokeWidth: 2.4),
            )
          else if (results != null && results.isEmpty)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Text(
                'Tidak ada lirik ditemukan. Coba ubah judul atau artis.',
                textAlign: TextAlign.center,
                style: TextStyle(color: HarmoniaColors.textMuted),
              ),
            )
          else if (results != null)
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                itemCount: results.length,
                separatorBuilder: (BuildContext context, int index) =>
                    const SizedBox(height: 8),
                itemBuilder: (BuildContext context, int index) {
                  final LyricsCandidate item = results[index];
                  return _CandidateTile(
                    candidate: item,
                    onTap: () => unawaited(_apply(item)),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _field(TextEditingController controller, String hint) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: kSheetCard,
        borderRadius: BorderRadius.circular(16),
      ),
      child: TextField(
        controller: controller,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => unawaited(_search()),
        decoration: InputDecoration(
          border: InputBorder.none,
          hintText: hint,
          filled: false,
          suffixIcon: IconButton(
            onPressed: () => unawaited(_search()),
            icon: const Icon(AppIcons.search, size: 18),
          ),
        ),
      ),
    );
  }
}

class _CandidateTile extends StatelessWidget {
  const _CandidateTile({required this.candidate, required this.onTap});

  final LyricsCandidate candidate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool synced = candidate.lyrics.isSynced;
    final Duration d = candidate.duration;
    final String duration = d == Duration.zero
        ? ''
        : '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')} · ';
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: kSheetCard,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    candidate.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$duration${candidate.artist}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: HarmoniaColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: synced
                    ? HarmoniaColors.accent.withValues(alpha: 0.2)
                    : Colors.white.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                synced ? 'Tersinkron' : 'Teks',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: synced ? HarmoniaColors.accent : Colors.white70,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
