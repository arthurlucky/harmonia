import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/ios_icons.dart';
import '../../app/motion.dart';
import '../../app/theme.dart';
import '../../data/models/playlist.dart';
import '../../data/models/song.dart';
import '../../data/repositories/library_repository.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/ios_widgets.dart';
import '../../shared/widgets/section_header.dart';
import '../../shared/widgets/song_tile.dart';
import '../player/playback_controller.dart';
import '../transfer/transfer_actions.dart';

enum _PlaylistAction { play, rename, export, delete }

class LibraryPage extends ConsumerWidget {
  const LibraryPage({super.key});

  Future<void> _createPlaylist(BuildContext context, WidgetRef ref) async {
    final String? name = await showNameDialog(
      context,
      title: 'Playlist baru',
      confirmLabel: 'Buat',
    );
    if (name == null || name.trim().isEmpty) return;
    await ref.read(libraryRepositoryProvider).createPlaylist(name);
  }

  Future<void> _playPlaylist(
    WidgetRef ref,
    BuildContext context,
    PlaylistSummary playlist,
  ) async {
    final List<Song> songs = await ref
        .read(libraryRepositoryProvider)
        .playlistSongsOnce(playlist.id);
    if (!context.mounted) return;
    if (songs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('"${playlist.name}" masih kosong.')),
      );
      return;
    }
    await ref
        .read(playbackControllerProvider.notifier)
        .playAll(songs, label: playlist.name);
  }

  Future<void> _onPlaylistAction(
    BuildContext context,
    WidgetRef ref,
    PlaylistSummary playlist,
    _PlaylistAction action,
  ) async {
    switch (action) {
      case _PlaylistAction.play:
        await _playPlaylist(ref, context, playlist);
      case _PlaylistAction.rename:
        final String? name = await showNameDialog(
          context,
          title: 'Ganti nama playlist',
          initial: playlist.name,
        );
        if (name == null || name.trim().isEmpty) return;
        await ref
            .read(libraryRepositoryProvider)
            .renamePlaylist(playlist.id, name);
      case _PlaylistAction.export:
        await exportPlaylistCsv(
          context,
          ref,
          name: playlist.name,
          playlistId: playlist.id,
        );
      case _PlaylistAction.delete:
        await ref.read(libraryRepositoryProvider).deletePlaylist(playlist.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<Song> liked =
        ref.watch(likedSongsProvider).value ?? const <Song>[];
    final List<PlaylistSummary> playlists =
        ref.watch(playlistsProvider).value ?? const <PlaylistSummary>[];
    final List<Song> recent =
        ref.watch(recentlyPlayedProvider).value ?? const <Song>[];
    final PlaybackState playback = ref.watch(playbackControllerProvider);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 160),
        children: <Widget>[
          LargeTitle(
            'Pustaka',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                IconButton(
                  tooltip: 'Impor & ekspor',
                  onPressed: () => context.push('/transfer'),
                  icon: const Icon(AppIcons.upload),
                ),
                IconButton(
                  tooltip: 'Playlist baru',
                  onPressed: () => unawaited(_createPlaylist(context, ref)),
                  icon: const Icon(AppIcons.playlistAdd),
                ),
              ],
            ),
          ),
          SectionHeader(
            title: 'Lagu disukai · ${liked.length}',
            actionLabel: liked.isEmpty ? null : 'Putar',
            onAction: liked.isEmpty
                ? null
                : () => unawaited(
                    ref
                        .read(playbackControllerProvider.notifier)
                        .playAll(liked, label: 'Lagu disukai'),
                  ),
          ),
          if (liked.isEmpty)
            const EmptyState(
              compact: true,
              icon: AppIcons.heart,
              title: 'Belum ada lagu disimpan',
              message: 'Tekan ikon hati pada pemutar untuk menyimpan lagu.',
            )
          else
            for (final Song song in liked)
              SongTile(
                song: song,
                isCurrent: playback.song?.id == song.id,
                onTap: () => unawaited(
                  ref
                      .read(playbackControllerProvider.notifier)
                      .playAll(
                        liked,
                        startIndex: liked.indexOf(song),
                        label: 'Lagu disukai',
                      ),
                ),
                trailing: IconButton(
                  tooltip: 'Hapus dari lagu disukai',
                  onPressed: () => unawaited(
                    ref
                        .read(libraryRepositoryProvider)
                        .setLiked(song, liked: false),
                  ),
                  icon: const Icon(
                    AppIcons.heartFill,
                    size: 18,
                    color: Color(0xFFFF5C7A),
                  ),
                ),
              ),
          SectionHeader(
            title: 'Playlist kamu · ${playlists.length}',
            actionLabel: 'Baru',
            onAction: () => unawaited(_createPlaylist(context, ref)),
          ),
          if (playlists.isEmpty)
            const EmptyState(
              compact: true,
              icon: AppIcons.library,
              title: 'Belum ada playlist',
              message:
                  'Buat playlist lokal, atau impor dari file CSV Spotify, '
                  'Apple Music dan lainnya.',
            )
          else
            for (final PlaylistSummary playlist in playlists)
              _PlaylistTile(
                playlist: playlist,
                onTap: () => unawaited(_playPlaylist(ref, context, playlist)),
                onAction: (_PlaylistAction action) => unawaited(
                  _onPlaylistAction(context, ref, playlist, action),
                ),
              ),
          SectionHeader(
            title: 'Riwayat',
            actionLabel: recent.isEmpty ? null : 'Putar',
            onAction: recent.isEmpty
                ? null
                : () => unawaited(
                    ref
                        .read(playbackControllerProvider.notifier)
                        .playAll(recent, label: 'Riwayat'),
                  ),
          ),
          if (recent.isEmpty)
            const EmptyState(
              compact: true,
              icon: AppIcons.history,
              title: 'Riwayat kosong',
              message: 'Lagu yang kamu putar akan muncul di sini.',
            )
          else
            for (final Song song in recent.take(5))
              SongTile(
                song: song,
                isCurrent: playback.song?.id == song.id,
                onTap: () => unawaited(
                  ref
                      .read(playbackControllerProvider.notifier)
                      .playAll(
                        recent,
                        startIndex: recent.indexOf(song),
                        label: 'Riwayat',
                      ),
                ),
              ),
        ],
      ),
    );
  }
}

class _PlaylistTile extends StatelessWidget {
  const _PlaylistTile({
    required this.playlist,
    required this.onTap,
    required this.onAction,
  });

  final PlaylistSummary playlist;
  final VoidCallback onTap;
  final ValueChanged<_PlaylistAction> onAction;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: 0.985,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
        child: Row(
          children: <Widget>[
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: HarmoniaColors.surfaceHigh,
              ),
              child: const Icon(
                AppIcons.library,
                color: HarmoniaColors.textMuted,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    playlist.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${playlist.trackCount} lagu',
                    style: const TextStyle(
                      fontSize: 13,
                      color: HarmoniaColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            PopupMenuButton<_PlaylistAction>(
              color: kSheetCard,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              icon: const Icon(
                AppIcons.moreVertical,
                size: 20,
                color: HarmoniaColors.textMuted,
              ),
              onSelected: onAction,
              itemBuilder: (BuildContext context) =>
                  const <PopupMenuEntry<_PlaylistAction>>[
                    PopupMenuItem<_PlaylistAction>(
                      value: _PlaylistAction.play,
                      child: Text('Putar'),
                    ),
                    PopupMenuItem<_PlaylistAction>(
                      value: _PlaylistAction.rename,
                      child: Text('Ganti nama'),
                    ),
                    PopupMenuItem<_PlaylistAction>(
                      value: _PlaylistAction.export,
                      child: Text('Ekspor ke CSV'),
                    ),
                    PopupMenuItem<_PlaylistAction>(
                      value: _PlaylistAction.delete,
                      child: Text(
                        'Hapus',
                        style: TextStyle(color: Color(0xFFFF6B6B)),
                      ),
                    ),
                  ],
            ),
          ],
        ),
      ),
    );
  }
}
