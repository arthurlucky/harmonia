import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/format.dart';
import '../../data/models/lyrics.dart';
import '../../data/models/song.dart';
import '../../data/repositories/lyrics_repository.dart';
import '../player/playback_controller.dart';

class LyricsPage extends ConsumerWidget {
  const LyricsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PlaybackState playback = ref.watch(playbackControllerProvider);
    final Song? song = playback.song;

    if (song == null) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: () => context.pop(),
            icon: const Icon(Icons.keyboard_arrow_down_rounded),
          ),
        ),
        body: const Center(
          child: Text(
            'Belum ada yang diputar.',
            style: TextStyle(color: HarmoniaColors.textMuted),
          ),
        ),
      );
    }

    final AsyncValue<Lyrics?> lyricsAsync = ref.watch(lyricsProvider(song));

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[Color(0xFF241B3A), HarmoniaColors.ink],
            stops: <double>[0, 0.55],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed: () => context.pop(),
                      icon: const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 28,
                      ),
                    ),
                    const Expanded(
                      child: Text(
                        'LIRIK',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 10.5,
                          letterSpacing: 2,
                          color: HarmoniaColors.textMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),
              Expanded(
                child: lyricsAsync.when(
                  data: (Lyrics? lyrics) {
                    if (lyrics == null) {
                      return const Center(
                        child: Text(
                          'Lirik tidak ditemukan.',
                          style: TextStyle(color: HarmoniaColors.textMuted),
                        ),
                      );
                    }
                    return _LyricsView(
                      lyrics: lyrics,
                      position: playback.position,
                      song: song,
                    );
                  },
                  loading: () => const Center(
                    child: SizedBox(
                      width: 32,
                      height: 32,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          HarmoniaColors.accent,
                        ),
                      ),
                    ),
                  ),
                  error: (_, __) => Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        const Icon(
                          Icons.error_outline_rounded,
                          size: 48,
                          color: HarmoniaColors.textMuted,
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Gagal memuat lirik.',
                          style: TextStyle(color: HarmoniaColors.textMuted),
                        ),
                        const SizedBox(height: 16),
                        OutlinedButton.icon(
                          onPressed: () => ref.refresh(lyricsProvider(song)),
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Coba lagi'),
                        ),
                      ],
                    ),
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

class _LyricsView extends ConsumerStatefulWidget {
  const _LyricsView({
    required this.lyrics,
    required this.position,
    required this.song,
  });

  final Lyrics lyrics;
  final Duration position;
  final Song song;

  @override
  State<_LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends ConsumerState<_LyricsView> {
  late ScrollController _scrollController;
  late StreamSubscription<Duration> _positionSubscription;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
  }

  @override
  void didUpdateWidget(_LyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ensureScrollPosition();
  }

  void _ensureScrollPosition() {
    final int index =
        widget.lyrics.indexAt(widget.position);
    if (index >= 0 && _scrollController.hasClients) {
      _scrollController.animateTo(
        index * 64.0 - MediaQuery.of(context).size.height / 2,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _positionSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final int activeIndex = widget.lyrics.indexAt(widget.position);

    return ListView.builder(
      controller: _scrollController,
      itemCount: widget.lyrics.lines.length,
      itemExtent: 64.0,
      itemBuilder: (BuildContext context, int index) {
        final LyricLine line = widget.lyrics.lines[index];
        final bool isActive = index == activeIndex;

        if (isActive) {
          return _ActiveLine(
            line: line,
            position: widget.position,
          );
        }
        return _InactiveLine(line: line);
      },
    );
  }
}

class _ActiveLine extends StatelessWidget {
  const _ActiveLine({required this.line, required this.position});

  final LyricLine line;
  final Duration position;

  @override
  Widget build(BuildContext context) {
    if (line.words.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        child: Center(
          child: Text(
            line.text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: HarmoniaColors.accent,
              height: 1.4,
            ),
          ),
        ),
      );
    }

    final List<TextSpan> spans = <TextSpan>[];
    for (final LyricWord word in line.words) {
      final bool isSung = position >= word.start;
      final Color color =
          isSung ? HarmoniaColors.accent : Colors.white70;
      spans.add(TextSpan(text: word.text, style: TextStyle(color: color)));
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
      child: Center(
        child: Text.rich(
          TextSpan(children: spans),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            height: 1.4,
          ),
        ),
      ),
    );
  }
}

class _InactiveLine extends StatelessWidget {
  const _InactiveLine({required this.line});

  final LyricLine line;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
      child: Center(
        child: Text(
          line.text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 16,
            color: Colors.white54,
            height: 1.4,
          ),
        ),
      ),
    );
  }
}
