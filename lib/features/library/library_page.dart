import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../data/models/playlist.dart';
import '../../data/models/song.dart';
import '../../data/repositories/library_repository.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/section_header.dart';
import '../../shared/widgets/song_tile.dart';
import '../player/playback_controller.dart';

class LibraryPage extends ConsumerWidget {
  const LibraryPage({super.key});

  Future<void> _createPlaylist(BuildContext context, WidgetRef ref) async {
    final String? name = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => const _CreatePlaylistDialog(),
    );
    if (name == null || name.trim().isEmpty) return;
    await ref.read(libraryRepositoryProvider).createPlaylist(name);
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
        padding: const EdgeInsets.only(bottom: 150),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Row(
              children: <Widget>[
                const Expanded(
                  child: Text(
                    'Library',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Playlist baru',
                  onPressed: () => _createPlaylist(context, ref),
                  icon: const Icon(Icons.playlist_add_rounded),
                ),
              ],
            ),
          ),
          SectionHeader(
            title: 'Liked songs · ${liked.length}',
            actionLabel: liked.isEmpty ? null : 'Putar',
            onAction: liked.isEmpty
                ? null
                : () => ref
                      .read(playbackControllerProvider.notifier)
                      .playAll(liked),
          ),
          if (liked.isEmpty)
            const EmptyState(
              compact: true,
              icon: Icons.favorite_border_rounded,
              title: 'Belum ada lagu disimpan',
              message: 'Tekan ikon hati pada mini player untuk menyimpan lagu.',
            )
          else
            for (final Song song in liked)
              SongTile(
                song: song,
                isCurrent: playback.song?.id == song.id,
                onTap: () => ref
                    .read(playbackControllerProvider.notifier)
                    .playAll(liked, startIndex: liked.indexOf(song)),
                trailing: IconButton(
                  tooltip: 'Hapus dari Liked',
                  onPressed: () => unawaited(
                    ref
                        .read(libraryRepositoryProvider)
                        .setLiked(song, liked: false),
                  ),
                  icon: const Icon(
                    Icons.favorite_rounded,
                    size: 18,
                    color: HarmoniaColors.accent,
                  ),
                ),
              ),
          SectionHeader(
            title: 'Playlist kamu · ${playlists.length}',
            actionLabel: 'Baru',
            onAction: () => _createPlaylist(context, ref),
          ),
          if (playlists.isEmpty)
            const EmptyState(
              compact: true,
              icon: Icons.queue_music_rounded,
              title: 'Belum ada playlist',
              message: 'Buat playlist lokal untuk mengelompokkan lagu favoritmu.',
            )
          else
            for (final PlaylistSummary playlist in playlists)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                leading: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    color: HarmoniaColors.surfaceHigh,
                  ),
                  child: const Icon(
                    Icons.queue_music_rounded,
                    color: HarmoniaColors.textMuted,
                  ),
                ),
                title: Text(
                  playlist.name,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                subtitle: Text(
                  '${playlist.trackCount} lagu',
                  style: const TextStyle(
                    fontSize: 12,
                    color: HarmoniaColors.textMuted,
                  ),
                ),
                trailing: IconButton(
                  tooltip: 'Hapus playlist',
                  onPressed: () => unawaited(
                    ref
                        .read(libraryRepositoryProvider)
                        .deletePlaylist(playlist.id),
                  ),
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    size: 19,
                    color: HarmoniaColors.textMuted,
                  ),
                ),
              ),
          SectionHeader(
            title: 'Riwayat',
            actionLabel: recent.isEmpty ? null : 'Lihat semua',
            onAction: recent.isEmpty ? null : () => context.go('/'),
          ),
          if (recent.isEmpty)
            const EmptyState(
              compact: true,
              icon: Icons.history_rounded,
              title: 'Riwayat kosong',
              message: 'Lagu yang kamu putar akan muncul di sini.',
            )
          else
            for (final Song song in recent.take(5))
              SongTile(
                song: song,
                isCurrent: playback.song?.id == song.id,
                onTap: () => ref
                    .read(playbackControllerProvider.notifier)
                    .playAll(recent, startIndex: recent.indexOf(song)),
              ),
        ],
      ),
    );
  }
}

class _CreatePlaylistDialog extends StatefulWidget {
  const _CreatePlaylistDialog();

  @override
  State<_CreatePlaylistDialog> createState() => _CreatePlaylistDialogState();
}

class _CreatePlaylistDialogState extends State<_CreatePlaylistDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: HarmoniaColors.surfaceHigh,
      title: const Text('Playlist baru', style: TextStyle(fontSize: 18)),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textInputAction: TextInputAction.done,
        onSubmitted: (String value) => Navigator.of(context).pop(value),
        decoration: const InputDecoration(hintText: 'Nama playlist'),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Buat'),
        ),
      ],
    );
  }
}
