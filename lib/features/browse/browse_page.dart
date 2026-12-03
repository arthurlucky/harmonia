import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/ios_icons.dart';
import '../../app/theme.dart';
import '../../data/models/media.dart';
import '../../data/models/song.dart';
import '../../data/repositories/music_repository.dart';
import '../../shared/widgets/artwork.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/shelf_view.dart';
import '../../shared/widgets/song_tile.dart';
import '../player/playback_controller.dart';

/// Album, artist or playlist detail, driven by a YouTube Music browse id.
class BrowsePage extends ConsumerWidget {
  const BrowsePage({required this.browseId, super.key});

  final String browseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<BrowsePageData> data = ref.watch(browseProvider(browseId));

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
          icon: const Icon(AppIcons.back, size: 22),
        ),
        title: const Text('Jelajahi', style: TextStyle(fontSize: 15)),
      ),
      body: data.when(
        loading: () => const _BrowseSkeleton(),
        error: (Object error, StackTrace stackTrace) => _BrowseError(
          message: '$error',
          onRetry: () => ref.invalidate(browseProvider(browseId)),
        ),
        data: (BrowsePageData page) => _BrowseBody(page: page),
      ),
    );
  }
}

class _BrowseBody extends ConsumerWidget {
  const _BrowseBody({required this.page});

  final BrowsePageData page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final PlaybackState playback = ref.watch(playbackControllerProvider);
    final Duration total = page.tracks.fold<Duration>(
      Duration.zero,
      (Duration sum, Song song) => sum + song.duration,
    );

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Artwork(
                seed: page.id,
                imageUrl: page.imageUrl,
                size: 124,
                radius: 14,
                icon: AppIcons.album,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      page.title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        letterSpacing: -0.3,
                      ),
                    ),
                    if (page.subtitle != null) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        page.subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: HarmoniaColors.textMuted,
                        ),
                      ),
                    ],
                    if (page.tracks.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        '${page.tracks.length} lagu'
                        '${total > Duration.zero ? ' · ${total.inMinutes} menit' : ''}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: HarmoniaColors.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        if (page.description != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Text(
              page.description!,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.55,
                color: HarmoniaColors.textMuted,
              ),
            ),
          ),
        if (page.tracks.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
            child: Row(
              children: <Widget>[
                FilledButton.icon(
                  onPressed: () => ref
                      .read(playbackControllerProvider.notifier)
                      .playAll(page.tracks, label: page.title),
                  icon: const Icon(AppIcons.play, size: 22),
                  label: const Text('Putar semua'),
                  style: FilledButton.styleFrom(
                    backgroundColor: HarmoniaColors.accent,
                    foregroundColor: HarmoniaColors.ink,
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: () {
                    final List<Song> shuffled = List<Song>.of(page.tracks)
                      ..shuffle();
                    ref
                        .read(playbackControllerProvider.notifier)
                        .playAll(shuffled, label: page.title);
                  },
                  icon: const Icon(AppIcons.shuffle, size: 18),
                  label: const Text('Acak'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Color(0xFF2A2731)),
                  ),
                ),
              ],
            ),
          ),
        for (int i = 0; i < page.tracks.length; i++)
          SongTile(
            song: page.tracks[i],
            isCurrent: playback.song?.id == page.tracks[i].id,
            onTap: () => ref
                .read(playbackControllerProvider.notifier)
                .playAll(page.tracks, startIndex: i, label: page.title),
          ),
        for (final MediaShelf shelf in page.shelves)
          ShelfView(
            shelf: shelf,
            currentSongId: playback.song?.id,
            onPlay: (List<Song> songs, int index) => ref
                .read(playbackControllerProvider.notifier)
                .playAll(songs, startIndex: index, label: shelf.title),
            onOpen: (MediaCard card) => context.push('/browse/${card.id}'),
          ),
      ],
    );
  }
}

class _BrowseError extends StatelessWidget {
  const _BrowseError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        EmptyState(
          icon: AppIcons.offline,
          title: 'Tidak bisa memuat halaman ini',
          message: message,
        ),
        TextButton.icon(
          onPressed: onRetry,
          icon: const Icon(AppIcons.refresh, size: 18),
          label: const Text('Coba lagi'),
        ),
      ],
    );
  }
}

class _BrowseSkeleton extends StatelessWidget {
  const _BrowseSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: <Widget>[
        Row(
          children: <Widget>[
            Container(
              width: 124,
              height: 124,
              decoration: BoxDecoration(
                color: HarmoniaColors.surfaceHigh,
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            const SizedBox(width: 16),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _Bar(width: 170, height: 20),
                  SizedBox(height: 10),
                  _Bar(width: 120, height: 12),
                  SizedBox(height: 8),
                  _Bar(width: 90, height: 12),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 26),
        for (int i = 0; i < 6; i++) ...<Widget>[
          const _Bar(width: double.infinity, height: 44),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: HarmoniaColors.surfaceHigh,
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }
}
