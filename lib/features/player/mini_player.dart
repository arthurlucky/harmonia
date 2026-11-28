import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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

    return Material(
      color: HarmoniaColors.surfaceHigh,
      child: InkWell(
        onTap: () => context.push('/now-playing'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(height: 2, color: const Color(0xFF2A2731)),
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
                          song.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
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
                      size: 20,
                      color: liked
                          ? HarmoniaColors.accent
                          : HarmoniaColors.textMuted,
                    ),
                  ),
                  IconButton(
                    tooltip: playback.isPlaying ? 'Pause' : 'Play',
                    onPressed: () => ref
                        .read(playbackControllerProvider.notifier)
                        .togglePlayPause(),
                    icon: Icon(
                      playback.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 26,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () =>
                        ref.read(playbackControllerProvider.notifier).stop(),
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
    );
  }
}
