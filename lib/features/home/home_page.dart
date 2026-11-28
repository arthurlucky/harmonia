import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/demo_data.dart';
import '../../data/models/song.dart';
import '../../data/repositories/library_repository.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/section_header.dart';
import '../../shared/widgets/song_tile.dart';
import '../player/playback_controller.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Song>> liked = ref.watch(likedSongsProvider);
    final AsyncValue<List<Song>> recent = ref.watch(recentlyPlayedProvider);
    final PlaybackState playback = ref.watch(playbackControllerProvider);
    final List<Song> likedSongs = liked.value ?? const <Song>[];
    final List<Song> recentSongs = recent.value ?? const <Song>[];

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 28),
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
          SectionHeader(
            title: 'Coba shell',
            actionLabel: 'M2 segera',
            onAction: () {},
          ),
          for (final Song song in demoSongs)
            SongTile(
              song: song,
              isCurrent: playback.song?.id == song.id,
              onTap: () =>
                  ref.read(playbackControllerProvider.notifier).play(song),
              trailing: Icon(
                playback.song?.id == song.id && playback.isPlaying
                    ? Icons.graphic_eq_rounded
                    : Icons.play_circle_outline_rounded,
                size: 22,
                color: playback.song?.id == song.id
                    ? HarmoniaColors.accent
                    : HarmoniaColors.textMuted,
              ),
            ),
          SectionHeader(
            title: 'Terakhir diputar',
            actionLabel: recentSongs.isEmpty ? null : 'Bersihkan',
            onAction: recentSongs.isEmpty
                ? null
                : () => unawaited(
                    ref.read(libraryRepositoryProvider).clearHistory(),
                  ),
          ),
          if (recentSongs.isEmpty)
            const EmptyState(
              compact: true,
              icon: Icons.history_rounded,
              title: 'Belum ada riwayat',
              message:
                  'Putar salah satu track demo di atas untuk mengisi '
                  'riwayat lokal.',
            )
          else
            for (final Song song in recentSongs.take(6))
              SongTile(
                song: song,
                onTap: () =>
                    ref.read(playbackControllerProvider.notifier).play(song),
              ),
        ],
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
            icon: const Icon(Icons.tune_rounded, size: 20),
          ),
        ],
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
      child: Material(
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[Color(0xFF3A2B63), Color(0xFF1B1726)],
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
                      Icons.favorite_rounded,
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
                    Icons.chevron_right_rounded,
                    color: HarmoniaColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
