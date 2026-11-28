import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/app_settings.dart';
import '../../data/models/lyrics.dart';
import '../../data/models/song.dart';
import '../../data/repositories/lyrics_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../player/playback_controller.dart';

/// Full-screen karaoke lyrics view with word-level highlighting.
class LyricsPage extends ConsumerStatefulWidget {
  const LyricsPage({super.key, required this.song});

  final Song song;

  @override
  ConsumerState<LyricsPage> createState() => _LyricsPageState();
}

class _LyricsPageState extends ConsumerState<LyricsPage> {
  late ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lyrics = ref.watch(lyricsProvider(widget.song));
    final playback = ref.watch(playbackControllerProvider);
    final settings = ref.watch(appSettingsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.song.title),
        centerTitle: true,
        elevation: 0,
      ),
      body: lyrics.when(
        data: (Lyrics? l) {
          if (l == null || l.isEmpty) {
            return _buildEmpty();
          }
          return _buildLyrics(l, playback, settings);
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object _, StackTrace __) => _buildError(),
      ),
    );
  }

  Widget _buildEmpty() => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const <Widget>[
            Icon(Icons.music_note_outlined, size: 64, color: Colors.white54),
            SizedBox(height: 16),
            Text(
              'Lirik tidak ditemukan',
              style: TextStyle(fontSize: 18, color: Colors.white70),
            ),
          ],
        ),
      );

  Widget _buildError() => Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            const Icon(Icons.error_outline, size: 64, color: Colors.white54),
            const SizedBox(height: 16),
            const Text(
              'Gagal memuat lirik',
              style: TextStyle(fontSize: 18, color: Colors.white70),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => ref.refresh(lyricsProvider(widget.song)),
              child: const Text('Coba Lagi'),
            ),
          ],
        ),
      );

  Widget _buildLyrics(
    Lyrics lyrics,
    AsyncValue<PlaybackState> playback,
    AsyncValue<AppSettings> settings,
  ) {
    final int offset = settings.maybeWhen(
      data: (AppSettings s) => s.lyricsOffsetMs,
      orElse: () => 0,
    );

    return playback.when(
      data: (PlaybackState state) {
        final Duration position = state.position;
        final Duration maxDuration = state.duration ?? Duration.zero;
        final Duration clamped = position.inMilliseconds > maxDuration.inMilliseconds
            ? maxDuration
            : position;
        final Duration adjusted = clamped + Duration(milliseconds: offset);
        final int currentIndex = lyrics.indexAt(adjusted);

        return Stack(
          children: <Widget>[
            ListView.builder(
              controller: _scrollController,
              itemExtent: 72,
              itemCount: lyrics.lines.length,
              itemBuilder: (BuildContext context, int i) {
                final LyricLine line = lyrics.lines[i];
                final bool isActive = i == currentIndex;
                final bool isNext = i == currentIndex + 1;

                return GestureDetector(
                  onTap: () {
                    ref.read(playbackControllerProvider.notifier).seek(line.start);
                    Navigator.pop(context);
                  },
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: isActive
                        ? _buildActiveWord(line, adjusted)
                        : Text(
                            line.text,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 18,
                              color: isNext ? Colors.white54 : Colors.white38,
                              height: 1.4,
                            ),
                          ),
                  ),
                );
              },
            ),
            if (lyrics.lines.isNotEmpty)
              Positioned(
                bottom: 24,
                left: 0,
                right: 0,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    _buildOffsetButton(context, -500),
                    const SizedBox(width: 24),
                    Text(
                      _sourceLabel(lyrics.source),
                      style: const TextStyle(fontSize: 12, color: Colors.white54),
                    ),
                    const SizedBox(width: 24),
                    _buildOffsetButton(context, 500),
                  ],
                ),
              ),
          ],
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (Object _, StackTrace __) => _buildError(),
    );
  }

  Widget _buildActiveWord(LyricLine line, Duration position) {
    if (line.words.isEmpty) {
      return Text(
        line.text,
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: Color(0xFFE9B872),
          height: 1.4,
        ),
      );
    }

    final TextSpan span = TextSpan(
      children: line.words.map((LyricWord w) {
        final bool isActive = position >= w.start && position < w.end;
        final bool isPassed = position >= w.end;

        return TextSpan(
          text: w.text,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: isActive
                ? const Color(0xFFE9B872)
                : isPassed
                    ? Colors.white70
                    : Colors.white38,
          ),
        );
      }).toList(),
    );

    return RichText(
      textAlign: TextAlign.center,
      text: span,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _buildOffsetButton(BuildContext context, int deltaMs) {
    return GestureDetector(
      onTap: () async {
        final repo = ref.read(settingsRepositoryProvider);
        final settings = await repo.readSettings();
        await repo.saveSettings(
          settings.copyWith(
            lyricsOffsetMs: settings.lyricsOffsetMs + deltaMs,
          ),
        );
      },
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          border: Border.all(color: Colors.white24),
          borderRadius: BorderRadius.circular(8),
        ),
        alignment: Alignment.center,
        child: Text(
          deltaMs > 0 ? '+${(deltaMs / 1000).toStringAsFixed(1)}s' : '${(deltaMs / 1000).toStringAsFixed(1)}s',
          style: const TextStyle(fontSize: 12, color: Colors.white70),
        ),
      ),
    );
  }

  String _sourceLabel(LyricsSource source) {
    return switch (source) {
      LyricsSource.lyricsPlus => 'BiniLyrics',
      LyricsSource.lrcLib => 'LRCLIB',
      LyricsSource.custom => 'Custom',
    };
  }
}
