import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../data/models/song.dart';
import '../../data/repositories/library_repository.dart';
import '../../shared/widgets/artwork.dart';
import 'playback_controller.dart';

class NowPlayingPage extends ConsumerWidget {
  const NowPlayingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PlaybackState playback = ref.watch(playbackControllerProvider);
    final Song? song = playback.song;
    final Set<String> likedIds =
        ref.watch(likedIdsProvider).value ?? const <String>{};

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

    final bool liked = likedIds.contains(song.id);
    final PlaybackController controller = ref.read(
      playbackControllerProvider.notifier,
    );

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
                        'SEDANG DIPUTAR',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 10.5,
                          letterSpacing: 2,
                          color: HarmoniaColors.textMuted,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Opsi lain',
                      onPressed: () {},
                      icon: const Icon(Icons.more_horiz_rounded),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 36),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: HarmoniaColors.violet.withValues(alpha: 0.28),
                          blurRadius: 60,
                          offset: const Offset(0, 24),
                        ),
                      ],
                    ),
                    child: Artwork(
                      seed: song.id,
                      imageUrl: song.thumbnailUrl,
                      size: MediaQuery.sizeOf(context).width - 72,
                      radius: 20,
                    ),
                  ),
                ),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            song.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            song.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              color: HarmoniaColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: liked ? 'Hapus dari Liked' : 'Simpan ke Liked',
                      onPressed: () => unawaited(
                        ref
                            .read(libraryRepositoryProvider)
                            .setLiked(song, liked: !liked),
                      ),
                      icon: Icon(
                        liked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        color: liked
                            ? HarmoniaColors.accent
                            : HarmoniaColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: _Scrubber(
                  position: playback.position,
                  duration: song.duration,
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    const IconButton(
                      tooltip: 'Acak',
                      onPressed: null,
                      icon: Icon(
                        Icons.shuffle_rounded,
                        color: HarmoniaColors.textMuted,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 14),
                    IconButton(
                      tooltip: 'Sebelumnya',
                      onPressed: playback.hasPrevious
                          ? controller.previous
                          : null,
                      icon: Icon(
                        Icons.skip_previous_rounded,
                        color: playback.hasPrevious
                            ? Colors.white
                            : HarmoniaColors.textMuted,
                        size: 34,
                      ),
                    ),
                    const SizedBox(width: 10),
                    _PlayButton(
                      isPlaying: playback.isPlaying,
                      onPressed: controller.togglePlayPause,
                    ),
                    const SizedBox(width: 10),
                    IconButton(
                      tooltip: 'Berikutnya',
                      onPressed: playback.hasNext ? controller.next : null,
                      icon: Icon(
                        Icons.skip_next_rounded,
                        color: playback.hasNext
                            ? Colors.white
                            : HarmoniaColors.textMuted,
                        size: 34,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const IconButton(
                      tooltip: 'Ulangi',
                      onPressed: null,
                      icon: Icon(
                        Icons.repeat_rounded,
                        color: HarmoniaColors.textMuted,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                playback.queue.length > 1
                    ? '${playback.index + 1} dari ${playback.queue.length} lagu'
                    : 'Mesin audio asli menyusul di M3',
                style: const TextStyle(
                  fontSize: 11,
                  letterSpacing: 0.4,
                  color: HarmoniaColors.textMuted,
                ),
              ),
              const SizedBox(height: 26),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.isPlaying, required this.onPressed});

  final bool isPlaying;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        width: 64,
        height: 64,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[HarmoniaColors.accent, Color(0xFFD08A46)],
          ),
        ),
        child: Icon(
          isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
          size: 34,
          color: HarmoniaColors.ink,
        ),
      ),
    );
  }
}

class _Scrubber extends StatelessWidget {
  const _Scrubber({required this.position, required this.duration});

  final Duration position;
  final Duration duration;

  String get _positionLabel => _label(position);

  String get _durationLabel =>
      duration == Duration.zero ? '--:--' : _label(duration);

  static String _label(Duration value) {
    final int minutes = value.inMinutes;
    final String seconds = (value.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final double rawProgress = duration.inMilliseconds == 0
        ? 0
        : position.inMilliseconds / duration.inMilliseconds;
    final double progress = rawProgress.clamp(0.0, 1.0).toDouble();

    return Column(
      children: <Widget>[
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 3,
            backgroundColor: const Color(0xFF2A2731),
            valueColor: const AlwaysStoppedAnimation<Color>(
              HarmoniaColors.accent,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              _positionLabel,
              style: const TextStyle(
                fontSize: 11,
                color: HarmoniaColors.textMuted,
              ),
            ),
            Text(
              _durationLabel,
              style: const TextStyle(
                fontSize: 11,
                color: HarmoniaColors.textMuted,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
