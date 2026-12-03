import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/ios_icons.dart';
import '../../app/liquid_glass.dart';
import '../../app/theme.dart';
import '../../core/format.dart';
import '../../data/models/media.dart';
import '../../data/models/song.dart';
import '../../data/repositories/library_repository.dart';
import '../../data/repositories/music_repository.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/section_header.dart';
import '../../shared/widgets/shelf_view.dart';
import '../../shared/widgets/song_tile.dart';
import '../player/playback_controller.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Song>> liked = ref.watch(likedSongsProvider);
    final AsyncValue<List<Song>> recent = ref.watch(recentlyPlayedProvider);
    final AsyncValue<List<MediaShelf>> feed = ref.watch(homeFeedProvider);
    final PlaybackState playback = ref.watch(playbackControllerProvider);
    final List<Song> likedSongs = liked.value ?? const <Song>[];
    final List<Song> recentSongs = recent.value ?? const <Song>[];

    void playSongs(List<Song> songs, int index, [String? label]) {
      ref.read(playbackControllerProvider.notifier).playAll(
        songs,
        startIndex: index,
        label: label,
      );
    }

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(homeFeedProvider);
          await ref.read(homeFeedProvider.future);
        },
        color: HarmoniaColors.accent,
        backgroundColor: HarmoniaColors.surfaceHigh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 150),
          children: <Widget>[
            _Header(onSettings: () => context.push('/settings')),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    greetingFor(DateTime.now()),
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Apa yang mau didengar hari ini?',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: HarmoniaColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            _LikedHero(
              count: likedSongs.length,
              onTap: () => context.go('/library'),
            ),
            ...feed.when(
              loading: () => const <Widget>[_FeedSkeleton()],
              error: (Object error, StackTrace stackTrace) => <Widget>[
                _FeedError(
                  message: '$error',
                  onRetry: () => ref.invalidate(homeFeedProvider),
                ),
              ],
              data: (List<MediaShelf> shelves) {
                if (shelves.isEmpty) {
                  return const <Widget>[
                    EmptyState(
                      icon: AppIcons.note,
                      title: 'Belum ada rekomendasi',
                      message:
                          'YouTube Music tidak mengirim satu pun rak untuk '
                          'akun anonim ini. Coba tarik ke bawah untuk memuat '
                          'ulang.',
                    ),
                  ];
                }
                return <Widget>[
                  for (final MediaShelf shelf in shelves)
                    ShelfView(
                      shelf: shelf,
                      currentSongId: playback.song?.id,
                      onPlay: (List<Song> songs, int index) =>
                          playSongs(songs, index, shelf.title),
                      onOpen: (MediaCard card) =>
                          context.push('/browse/${card.id}'),
                    ),
                ];
              },
            ),
            if (recentSongs.isNotEmpty) ...<Widget>[
              SectionHeader(
                title: 'Terakhir diputar',
                actionLabel: 'Bersihkan',
                onAction: () => unawaited(
                  ref.read(libraryRepositoryProvider).clearHistory(),
                ),
              ),
              for (final Song song in recentSongs.take(4))
                SongTile(
                  song: song,
                  isCurrent: playback.song?.id == song.id,
                  onTap: () => playSongs(recentSongs, recentSongs.indexOf(song), 'Terakhir diputar'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onSettings});

  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
      child: Row(
        children: <Widget>[
          const Text(
            'HARMONIA',
            style: TextStyle(
              fontSize: 12,
              letterSpacing: 5,
              fontWeight: FontWeight.w600,
              color: HarmoniaColors.accent,
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Pengaturan',
            onPressed: onSettings,
            icon: const Icon(AppIcons.tune, size: 20),
          ),
        ],
      ),
    );
  }
}

class _FeedError extends StatelessWidget {
  const _FeedError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        EmptyState(
          icon: AppIcons.offline,
          title: 'Katalog tidak terjangkau',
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

class _FeedSkeleton extends StatelessWidget {
  const _FeedSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 22, 20, 12),
          child: _Bar(width: 120, height: 16),
        ),
        for (int i = 0; i < 4; i++)
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: _Bar(width: double.infinity, height: 44),
          ),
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

class _LikedHero extends StatelessWidget {
  const _LikedHero({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: LiquidGlassContainer(
        borderRadius: 18,
        blur: 24,
        opacity: 0.06,
        padding: EdgeInsets.zero,
        child: Material(
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[
                    const Color(0xFF3A2B63).withValues(alpha: 0.55),
                    const Color(0xFF1B1726).withValues(alpha: 0.35),
                  ],
                ),
              ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: HarmoniaColors.accent.withValues(alpha: 0.16),
                    ),
                    child: const Icon(
                      AppIcons.heartFill,
                      color: HarmoniaColors.accent,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Text(
                          'Liked songs',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          count == 0
                              ? 'Belum ada lagu yang disimpan'
                              : '$count lagu tersimpan di perangkat',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: HarmoniaColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    AppIcons.chevronRight,
                    color: HarmoniaColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }
}
