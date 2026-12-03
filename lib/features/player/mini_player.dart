import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/ios_icons.dart';
import '../../app/liquid_glass.dart';
import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../data/models/song.dart';
import '../../data/repositories/library_repository.dart';
import '../../shared/widgets/artwork.dart';
import 'playback_controller.dart';
import 'playback_engine.dart';

/// Persistent "now playing" pill shown above the tab bar.
///
/// Tap to open Now Playing; swipe sideways to skip tracks.
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PlaybackState playback = ref.watch(playbackControllerProvider);
    final Song? song = playback.song;

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 360),
      switchInCurve: Motion.emphasized,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (Widget child, Animation<double> animation) {
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.6),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        );
      },
      child: song == null
          ? const SizedBox.shrink(key: ValueKey<String>('none'))
          : _Pill(
              key: const ValueKey<String>('pill'),
              song: song,
              playback: playback,
            ),
    );
  }
}

class _Pill extends ConsumerWidget {
  const _Pill({required this.song, required this.playback, super.key});

  final Song song;
  final PlaybackState playback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool liked = (ref.watch(likedIdsProvider).value ?? const <String>{})
        .contains(song.id);
    final PlaybackController controller = ref.read(
      playbackControllerProvider.notifier,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: GestureDetector(
        onTap: () => context.push('/now-playing'),
        onHorizontalDragEnd: (DragEndDetails details) {
          final double velocity = details.primaryVelocity ?? 0;
          if (velocity < -350 && playback.hasNext) {
            HapticFeedback.selectionClick();
            controller.next();
          } else if (velocity > 350 && playback.hasPrevious) {
            HapticFeedback.selectionClick();
            controller.previous();
          }
        },
        child: LiquidGlassContainer(
          borderRadius: 32,
          blur: 28,
          opacity: 0.12,
          padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
          child: Row(
            children: <Widget>[
              Artwork(
                seed: song.id,
                imageUrl: song.thumbnailUrl,
                size: 48,
                radius: 24,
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
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      playback.isLoading
                          ? 'Memuat…'
                          : (playback.error ?? song.artist),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: playback.error != null
                            ? const Color(0xFFFF9A9A)
                            : const Color(0xB3FFFFFF),
                      ),
                    ),
                  ],
                ),
              ),
              Pressable(
                onTap: () => unawaited(
                  ref
                      .read(libraryRepositoryProvider)
                      .setLiked(song, liked: !liked),
                ),
                haptic: true,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(
                    liked ? AppIcons.heartFill : AppIcons.heart,
                    size: 24,
                    color: liked ? const Color(0xFFFF5C7A) : Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Pressable(
                onTap: controller.togglePlayPause,
                scale: 0.9,
                child: Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: playback.isLoading
                      ? const CupertinoActivityIndicator(
                          radius: 11,
                          color: HarmoniaColors.ink,
                        )
                      : Icon(
                          playback.playing ? AppIcons.pause : AppIcons.play,
                          size: 24,
                          color: HarmoniaColors.ink,
                        ),
                ),
              ),
              Pressable(
                onTap: playback.hasNext ? controller.next : null,
                scale: 0.88,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
                  child: Icon(
                    AppIcons.next,
                    size: 28,
                    color: playback.hasNext
                        ? Colors.white
                        : const Color(0x66FFFFFF),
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
