import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/liquid_glass.dart';
import '../../app/theme.dart';
import '../../data/models/song.dart';
import '../../data/repositories/library_repository.dart';
import '../../shared/widgets/artwork.dart';
import 'playback_controller.dart';

/// Persistent "now playing" strip shown above the navigation bar.
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PlaybackState playback = ref.watch(playbackControllerProvider);
    final Song? song = playback.song;
    if (song == null) return const SizedBox.shrink();

    final Set<String> likedIds =
        ref.watch(likedIdsProvider).value ?? const <String>{};
    final bool liked = likedIds.contains(song.id);
    final PlaybackController controller = ref.read(
      playbackControllerProvider.notifier,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
      child: LiquidGlassContainer(
        borderRadius: 20,
        blur: 22,
        opacity: 0.10,
        padding: EdgeInsets.zero,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => context.push('/now-playing'),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _ProgressLine(
                  position: playback.position,
                  duration: playback.duration,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                  child: Row(
                    children: <Widget>[
                      Artwork(
                        seed: song.id,
                        imageUrl: song.thumbnailUrl,
                        size: 40,
                        radius: 8,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              song.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              playback.isLoading
                                  ? 'Memuat…'
                                  : (playback.error ?? song.artist),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: playback.error != null
                                    ? const Color(0xFFE08A8A)
                                    : HarmoniaColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip:
                            liked ? 'Hapus dari Liked' : 'Simpan ke Liked',
                        onPressed: () => unawaited(
                          ref
                              .read(libraryRepositoryProvider)
                              .setLiked(song, liked: !liked),
                        ),
                        icon: Icon(
                          liked
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 20,
                          color: liked
                              ? HarmoniaColors.accent
                              : HarmoniaColors.textMuted,
                        ),
                      ),
                      IconButton(
                        tooltip: playback.playing ? 'Pause' : 'Play',
                        onPressed: controller.togglePlayPause,
                        icon: Icon(
                          playback.isLoading
                              ? Icons.hourglass_empty_rounded
                              : (playback.playing
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded),
                          size: 26,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tutup',
                        onPressed: controller.stop,
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: HarmoniaColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressLine extends StatelessWidget {
  const _ProgressLine({required this.position, required this.duration});

  final Duration position;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final double value = duration.inMilliseconds <= 0
        ? 0
        : (position.inMilliseconds / duration.inMilliseconds)
              .clamp(0.0, 1.0)
              .toDouble();
    return SizedBox(
      height: 2,
      child: LinearProgressIndicator(
        value: value,
        minHeight: 2,
        backgroundColor: const Color(0xFF2A2731),
        valueColor: const AlwaysStoppedAnimation<Color>(HarmoniaColors.accent),
      ),
    );
  }
}
